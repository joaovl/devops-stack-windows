# =============================================================================
# setup-all.ps1 - one-shot installer
# Runs the whole chain:
#   00 install/verify Docker Desktop
#   01 download images + archive them for offline use   (or 02 when -Offline)
#   03 start Jenkins, Wiki.js, ReportPortal and monitoring
#   04 health-check everything and trigger the smoke test
#
#   .\setup-all.ps1              # normal (online) first-time setup
#   .\setup-all.ps1 -Offline     # air-gapped machine: load images from ..\images
# =============================================================================
param([switch]$Offline)
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot

& "$here\00-install-docker-desktop.ps1"

if ($Offline) {
    & "$here\02-load-images-offline.ps1"
} else {
    & "$here\01-download-and-save-images.ps1"
}

& "$here\03-start-stack.ps1"
& "$here\04-health-check.ps1"
