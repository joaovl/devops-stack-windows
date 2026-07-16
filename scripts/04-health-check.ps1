# =============================================================================
# 04-health-check.ps1
# End-to-end verification that the whole infrastructure is up and CONNECTED:
#   - every web endpoint answers
#   - Jenkins authenticates the Build user and has the smoke-test job
#   - Prometheus actually scrapes its targets (jenkins, cadvisor, node-exporter)
#   - Grafana has the Prometheus datasource wired up
#   - triggers a first run of the Jenkins "infrastructure-smoke-test" pipeline
#
# Exit code 0 = all green, 1 = at least one check failed.
# =============================================================================
$ErrorActionPreference = "SilentlyContinue"
$root = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Force "$root\logs" | Out-Null
Start-Transcript -Path "$root\logs\04-health-check_$(Get-Date -Format yyyyMMdd-HHmmss).log" | Out-Null

$results = New-Object System.Collections.ArrayList

function Test-Endpoint {
    param([string]$Name, [string]$Url, [int[]]$OkCodes = @(200), [hashtable]$Headers = @{}, [int]$Retries = 1, [int]$DelaySec = 10)
    for ($i = 1; $i -le $Retries; $i++) {
        try {
            $r = Invoke-WebRequest -Uri $Url -Headers $Headers -UseBasicParsing -TimeoutSec 15
            $code = [int]$r.StatusCode
        } catch {
            if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode } else { $code = 0 }
        }
        if ($OkCodes -contains $code) {
            [void]$results.Add([pscustomobject]@{ Check = $Name; Status = "OK"; Detail = "HTTP $code $Url" })
            return $true
        }
        if ($i -lt $Retries) { Start-Sleep -Seconds $DelaySec }
    }
    [void]$results.Add([pscustomobject]@{ Check = $Name; Status = "FAIL"; Detail = "HTTP $code $Url" })
    return $false
}

$auth = "Basic " + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("Build:buildpass"))

Write-Host "Running health checks (services still booting are retried for a while)..." -ForegroundColor Cyan

# --- endpoint availability -----------------------------------------------------
Test-Endpoint "Jenkins UI"            "http://localhost:8080/login"           -Retries 18 | Out-Null
Test-Endpoint "Jenkins auth (Build)"  "http://localhost:8080/api/json"        -Headers @{Authorization = $auth} -Retries 3 | Out-Null
Test-Endpoint "Jenkins smoke-test job" "http://localhost:8080/job/infrastructure-smoke-test/api/json" -Headers @{Authorization = $auth} -Retries 6 | Out-Null
Test-Endpoint "Jenkins metrics (/prometheus)" "http://localhost:8080/prometheus/" -Retries 3 | Out-Null
Test-Endpoint "Wiki.js"               "http://localhost:3000/"                -Retries 12 | Out-Null
Test-Endpoint "ReportPortal UI"       "http://localhost:9080/ui/"             -Retries 30 -DelaySec 15 | Out-Null
Test-Endpoint "ReportPortal API"      "http://localhost:9080/api/info"        -OkCodes @(200,401,403) -Retries 10 -DelaySec 15 | Out-Null
Test-Endpoint "Grafana"               "http://localhost:3300/api/health"      -Retries 12 | Out-Null
Test-Endpoint "Prometheus"            "http://localhost:9090/-/healthy"       -Retries 6 | Out-Null
Test-Endpoint "Telegraf (containers)" "http://localhost:9273/metrics"         -Retries 6 | Out-Null
Test-Endpoint "node-exporter"         "http://localhost:9100/metrics"         -Retries 3 | Out-Null

# --- Prometheus really scrapes its targets -------------------------------------
try {
    $t = (Invoke-WebRequest -Uri "http://localhost:9090/api/v1/targets" -UseBasicParsing -TimeoutSec 15).Content | ConvertFrom-Json
    $up    = @($t.data.activeTargets | Where-Object { $_.health -eq "up" })
    $total = @($t.data.activeTargets).Count
    $status = "FAIL"; if ($up.Count -ge 3) { $status = "OK" }
    [void]$results.Add([pscustomobject]@{ Check = "Prometheus targets"; Status = $status; Detail = "$($up.Count)/$total targets up ($(($up.labels.job | Sort-Object -Unique) -join ', '))" })
} catch {
    [void]$results.Add([pscustomobject]@{ Check = "Prometheus targets"; Status = "FAIL"; Detail = "targets API unreachable" })
}

# --- Grafana -> Prometheus datasource wired -------------------------------------
try {
    $ds = (Invoke-WebRequest -Uri "http://localhost:3300/api/datasources" -Headers @{Authorization = $auth} -UseBasicParsing -TimeoutSec 15).Content | ConvertFrom-Json
    $status = "FAIL"; if ($ds | Where-Object { $_.type -eq "prometheus" }) { $status = "OK" }
    [void]$results.Add([pscustomobject]@{ Check = "Grafana datasource"; Status = $status; Detail = "Prometheus datasource provisioned" })
} catch {
    [void]$results.Add([pscustomobject]@{ Check = "Grafana datasource"; Status = "FAIL"; Detail = "datasource API unreachable" })
}

# --- Telegraf sees the ReportPortal containers (per-container monitoring) -------
try {
    $m = (Invoke-WebRequest -Uri 'http://localhost:9090/api/v1/query?query=count(docker_container_mem_usage)' -UseBasicParsing -TimeoutSec 15).Content | ConvertFrom-Json
    $n = 0; if ($m.data.result) { $n = [int]$m.data.result[0].value[1] }
    $status = "FAIL"; if ($n -ge 10) { $status = "OK" }
    [void]$results.Add([pscustomobject]@{ Check = "Per-container metrics"; Status = $status; Detail = "$n containers reporting to Prometheus via Telegraf" })
} catch {
    [void]$results.Add([pscustomobject]@{ Check = "Per-container metrics"; Status = "FAIL"; Detail = "query failed" })
}

# --- trigger the Jenkins smoke-test pipeline (crumb + basic auth) ----------------
try {
    $s = New-Object Microsoft.PowerShell.Commands.WebRequestSession
    $crumb = (Invoke-WebRequest -Uri "http://localhost:8080/crumbIssuer/api/json" -Headers @{Authorization = $auth} -WebSession $s -UseBasicParsing -TimeoutSec 15).Content | ConvertFrom-Json
    Invoke-WebRequest -Uri "http://localhost:8080/job/infrastructure-smoke-test/build" -Method POST `
        -Headers @{ Authorization = $auth; ($crumb.crumbRequestField) = $crumb.crumb } `
        -WebSession $s -UseBasicParsing -TimeoutSec 15 | Out-Null
    [void]$results.Add([pscustomobject]@{ Check = "Smoke-test triggered"; Status = "OK"; Detail = "build queued - see http://localhost:8080/job/infrastructure-smoke-test/" })
} catch {
    [void]$results.Add([pscustomobject]@{ Check = "Smoke-test triggered"; Status = "FAIL"; Detail = "could not queue build: $($_.Exception.Message)" })
}

# --- report ----------------------------------------------------------------------
Write-Host ""
$results | Format-Table -AutoSize
$failed = @($results | Where-Object { $_.Status -eq "FAIL" })
if ($failed.Count -eq 0) {
    Write-Host "ALL CHECKS PASSED - the infrastructure is up and connected." -ForegroundColor Green
    Stop-Transcript | Out-Null
    exit 0
} else {
    Write-Host "$($failed.Count) check(s) FAILED. See docs\index.html - Troubleshooting." -ForegroundColor Red
    Write-Host "Tip: ReportPortal needs 3-5 minutes on first boot; re-run this script."
    Stop-Transcript | Out-Null
    exit 1
}
