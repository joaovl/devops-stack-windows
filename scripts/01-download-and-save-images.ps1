# =============================================================================
# 01-download-and-save-images.ps1
# ONLINE step (needs internet ONCE):
#   1. Builds the custom Jenkins image (plugins baked in).
#   2. Pulls every image used by both compose projects (main stack + ReportPortal).
#   3. Exports each image to  ..\images\*.tar  with `docker save`, so the whole
#      stack can later be restored on this or any other machine WITHOUT
#      internet access (see 02-load-images-offline.ps1).
#
# Usage:
#   .\01-download-and-save-images.ps1            # skips tars that already exist
#   .\01-download-and-save-images.ps1 -Force     # re-exports everything
# =============================================================================
param([switch]$Force)
$ErrorActionPreference = "Stop"
$root     = Split-Path -Parent $PSScriptRoot
$imageDir = "$root\images"
New-Item -ItemType Directory -Force $imageDir, "$root\logs" | Out-Null
Start-Transcript -Path "$root\logs\01-download-images_$(Get-Date -Format yyyyMMdd-HHmmss).log" | Out-Null

docker info *> $null
if ($LASTEXITCODE -ne 0) { Write-Error "Docker engine is not running. Run 00-install-docker-desktop.ps1 first." }

# --- Step 1: build the custom Jenkins image -----------------------------------
Write-Host "`n=== Building custom Jenkins image (plugins pre-installed) ===" -ForegroundColor Cyan
docker compose -p devops-stack -f "$root\docker-compose.yml" build jenkins
if ($LASTEXITCODE -ne 0) { Write-Error "Jenkins image build failed." }

# --- Step 2: pull all images of both stacks -----------------------------------
Write-Host "`n=== Pulling main stack images ===" -ForegroundColor Cyan
docker compose -p devops-stack -f "$root\docker-compose.yml" pull --ignore-buildable
if ($LASTEXITCODE -ne 0) { Write-Error "Pull failed for the main stack." }

Write-Host "`n=== Pulling ReportPortal images (large - several GB, be patient) ===" -ForegroundColor Cyan
docker compose -p reportportal -f "$root\reportportal\docker-compose.yml" -f "$root\reportportal\docker-compose.override.yml" pull
if ($LASTEXITCODE -ne 0) { Write-Error "Pull failed for ReportPortal." }

# --- Step 3: collect the exact image list from the compose files --------------
$images = @()
$images += docker compose -p devops-stack   -f "$root\docker-compose.yml" config --images
$images += docker compose -p reportportal   -f "$root\reportportal\docker-compose.yml" -f "$root\reportportal\docker-compose.override.yml" config --images
$images = $images | Where-Object { $_ } | Sort-Object -Unique

# --- Step 4: docker save each image to ..\images ------------------------------
Write-Host "`n=== Exporting $($images.Count) images to $imageDir ===" -ForegroundColor Cyan
foreach ($img in $images) {
    $file = Join-Path $imageDir (($img -replace '[/:]', '_') + ".tar")
    if ((Test-Path $file) -and -not $Force) {
        Write-Host "  [skip] $img (already saved)" -ForegroundColor DarkGray
        continue
    }
    Write-Host "  [save] $img -> $(Split-Path -Leaf $file)"
    docker save -o $file $img
    if ($LASTEXITCODE -ne 0) { Write-Error "docker save failed for $img" }
}

$sizeGB = [math]::Round((Get-ChildItem $imageDir -Filter *.tar | Measure-Object Length -Sum).Sum / 1GB, 2)
Write-Host "`nDone. $($images.Count) images archived in $imageDir ($sizeGB GB total)." -ForegroundColor Green
Write-Host "This folder is your offline cache - copy it (plus this whole devops-stack folder) to any machine and run 02-load-images-offline.ps1."
Stop-Transcript | Out-Null
