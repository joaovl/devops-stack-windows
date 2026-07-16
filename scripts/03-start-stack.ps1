# =============================================================================
# 03-start-stack.ps1
# Starts BOTH compose projects:
#   devops-stack : Jenkins (8080), Wiki.js (3000), Grafana (3300),
#                  Prometheus (9090), cAdvisor (8088), node-exporter (9100)
#   reportportal : full ReportPortal on http://localhost:9080
#
# Works offline as long as the images are present locally (script 01 or 02).
# =============================================================================
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Force "$root\logs" | Out-Null
Start-Transcript -Path "$root\logs\03-start-stack_$(Get-Date -Format yyyyMMdd-HHmmss).log" | Out-Null

# --- make sure the engine is up ------------------------------------------------
docker info *> $null
if ($LASTEXITCODE -ne 0) {
    $dd = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    if (Test-Path $dd) { Write-Host "Starting Docker Desktop..." -ForegroundColor Cyan; Start-Process $dd }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt 300) {
        docker info *> $null
        if ($LASTEXITCODE -eq 0) { break }
        Start-Sleep -Seconds 5
    }
    docker info *> $null
    if ($LASTEXITCODE -ne 0) { Write-Error "Docker engine did not start within 5 minutes." }
}

# --- start the main stack -------------------------------------------------------
Write-Host "`n=== Starting main stack (Jenkins / Wiki.js / monitoring) ===" -ForegroundColor Cyan
docker compose -p devops-stack -f "$root\docker-compose.yml" up -d
if ($LASTEXITCODE -ne 0) { Write-Error "Failed to start the main stack." }

# --- start ReportPortal ----------------------------------------------------------
Write-Host "`n=== Starting ReportPortal (first boot takes 3-5 minutes) ===" -ForegroundColor Cyan
docker compose -p reportportal -f "$root\reportportal\docker-compose.yml" -f "$root\reportportal\docker-compose.override.yml" up -d
if ($LASTEXITCODE -ne 0) { Write-Error "Failed to start ReportPortal." }

Write-Host "`n=== Containers ===" -ForegroundColor Cyan
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

Write-Host ""
Write-Host "Stack is starting. Give Jenkins ~1-2 min and ReportPortal ~3-5 min on first boot." -ForegroundColor Green
Write-Host ""
Write-Host "  Jenkins        http://localhost:8080   (Build / buildpass)"
Write-Host "  Wiki.js        http://localhost:3000   (create admin on first visit)"
Write-Host "  ReportPortal   http://localhost:9080   (superadmin / erebus  - change it!)"
Write-Host "  Grafana        http://localhost:3300   (Build / buildpass)"
Write-Host "  Prometheus     http://localhost:9090"
Write-Host "  cAdvisor       http://localhost:8088"
Write-Host ""
Write-Host "Run 04-health-check.ps1 to verify everything is connected." -ForegroundColor Cyan
Stop-Transcript | Out-Null
