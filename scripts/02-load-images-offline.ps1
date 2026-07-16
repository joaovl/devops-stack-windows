# =============================================================================
# 02-load-images-offline.ps1
# OFFLINE step - no internet required.
# Restores every image archived in ..\images\*.tar into the local Docker
# engine with `docker load`. Run this instead of 01-download-and-save-images
# when the machine has no internet (or after a `docker system prune`).
# =============================================================================
$ErrorActionPreference = "Stop"
$root     = Split-Path -Parent $PSScriptRoot
$imageDir = "$root\images"
New-Item -ItemType Directory -Force "$root\logs" | Out-Null
Start-Transcript -Path "$root\logs\02-load-images_$(Get-Date -Format yyyyMMdd-HHmmss).log" | Out-Null

docker info *> $null
if ($LASTEXITCODE -ne 0) { Write-Error "Docker engine is not running. Run 00-install-docker-desktop.ps1 first." }

$tars = Get-ChildItem $imageDir -Filter *.tar -ErrorAction SilentlyContinue
if (-not $tars) { Write-Error "No .tar archives found in $imageDir. Run 01-download-and-save-images.ps1 on a machine with internet first." }

Write-Host "Loading $($tars.Count) image archives from $imageDir ..." -ForegroundColor Cyan
foreach ($tar in $tars) {
    Write-Host "  [load] $($tar.Name)"
    docker load -i $tar.FullName
    if ($LASTEXITCODE -ne 0) { Write-Error "docker load failed for $($tar.Name)" }
}

Write-Host "`nAll images restored. You can now run 03-start-stack.ps1 - no internet needed." -ForegroundColor Green
Stop-Transcript | Out-Null
