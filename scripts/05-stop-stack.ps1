# =============================================================================
# 05-stop-stack.ps1
# Stops both compose projects. Data volumes (Jenkins config, wiki content,
# ReportPortal DB, Grafana dashboards) are KEPT by default.
#
#   .\05-stop-stack.ps1               # stop containers, keep all data
#   .\05-stop-stack.ps1 -RemoveData   # stop AND delete every volume (fresh start)
# =============================================================================
param([switch]$RemoveData)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

$extra = @()
if ($RemoveData) {
    Write-Host "WARNING: -RemoveData deletes ALL persisted data (Jenkins jobs, wiki pages, test results)." -ForegroundColor Yellow
    $extra = @("--volumes")
}

Write-Host "Stopping ReportPortal..." -ForegroundColor Cyan
docker compose -p reportportal -f "$root\reportportal\docker-compose.yml" -f "$root\reportportal\docker-compose.override.yml" down @extra

Write-Host "Stopping main stack..." -ForegroundColor Cyan
docker compose -p devops-stack -f "$root\docker-compose.yml" down @extra

Write-Host "Done. Images stay in the local Docker cache (and in ..\images\*.tar) - restart anytime with 03-start-stack.ps1, no internet needed." -ForegroundColor Green
