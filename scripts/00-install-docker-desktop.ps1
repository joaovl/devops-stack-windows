# =============================================================================
# 00-install-docker-desktop.ps1
# Installs Docker Desktop via Chocolatey (if not already installed), makes
# sure WSL2 is enabled, starts Docker Desktop and waits for the engine.
#
# Run from an ELEVATED PowerShell if Docker is not installed yet:
#   powershell -ExecutionPolicy Bypass -File .\00-install-docker-desktop.ps1
#
# Idempotent: safe to run again - it skips anything already done.
# =============================================================================
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Force "$root\logs" | Out-Null
Start-Transcript -Path "$root\logs\00-install-docker_$(Get-Date -Format yyyyMMdd-HHmmss).log" | Out-Null

function Wait-DockerEngine {
    param([int]$TimeoutSeconds = 300)
    Write-Host "Waiting for the Docker engine to answer (max $TimeoutSeconds s)..." -ForegroundColor Cyan
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        docker info *> $null
        if ($LASTEXITCODE -eq 0) { Write-Host "Docker engine is up." -ForegroundColor Green; return $true }
        Start-Sleep -Seconds 5
    }
    return $false
}

# --- Step 1: Chocolatey must be present (assumed per project requirements) ---
if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
    Write-Error "Chocolatey not found. Install it first: https://chocolatey.org/install"
}
Write-Host "Chocolatey $(choco --version) found." -ForegroundColor Green

# --- Step 2: Install Docker Desktop if missing --------------------------------
if (Get-Command docker -ErrorAction SilentlyContinue) {
    Write-Host "Docker already installed: $(docker --version)" -ForegroundColor Green
} else {
    Write-Host "Installing Docker Desktop via Chocolatey (requires admin)..." -ForegroundColor Cyan

    # WSL2 prerequisites - no-ops when already enabled
    dism.exe /online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart
    dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart
    wsl --set-default-version 2

    choco install docker-desktop -y --no-progress
    if ($LASTEXITCODE -ne 0) { Write-Error "choco install docker-desktop failed (exit $LASTEXITCODE)." }

    Write-Host ""
    Write-Host "IMPORTANT: a REBOOT (or at least sign out/in) is usually required after" -ForegroundColor Yellow
    Write-Host "the first Docker Desktop install so your user joins the 'docker-users'" -ForegroundColor Yellow
    Write-Host "group. Reboot, then re-run this script to continue." -ForegroundColor Yellow

    # refresh PATH for this session so 'docker' resolves without a new shell
    $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
}

# --- Step 3: Start Docker Desktop and wait for the engine ---------------------
docker info *> $null
if ($LASTEXITCODE -ne 0) {
    $dd = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    if (Test-Path $dd) {
        Write-Host "Starting Docker Desktop..." -ForegroundColor Cyan
        Start-Process $dd
    }
    if (-not (Wait-DockerEngine)) {
        Write-Error "Docker engine did not come up within the timeout. Open Docker Desktop manually and check its status (see docs\index.html - Troubleshooting)."
    }
}

Write-Host ""
Write-Host "Docker is ready:" -ForegroundColor Green
docker version --format "  Client {{.Client.Version}} / Server {{.Server.Version}}"
Stop-Transcript | Out-Null
