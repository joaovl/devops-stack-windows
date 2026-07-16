# DevOps Test Infrastructure (Windows / Docker Desktop)

Jenkins (8080, `Build`/`buildpass`) + Wiki.js (3000) + ReportPortal (9080) +
Grafana/Prometheus/Telegraf monitoring (3300/9090/9273). Fully scripted,
offline-capable once images are archived.

**Full guide: open [`docs/index.html`](docs/index.html) in a browser.**

## Quick start

```powershell
cd scripts
powershell -ExecutionPolicy Bypass -File .\setup-all.ps1          # online first-time setup
powershell -ExecutionPolicy Bypass -File .\setup-all.ps1 -Offline # air-gapped machine
```

| Script | Purpose |
|---|---|
| `00-install-docker-desktop.ps1` | Install/verify Docker Desktop (choco) + WSL2 |
| `01-download-and-save-images.ps1` | Pull everything once, archive to `images\*.tar` |
| `02-load-images-offline.ps1` | Restore images without internet |
| `03-start-stack.ps1` | Start both compose projects |
| `04-health-check.ps1` | Verify all services are up and connected, trigger smoke test |
| `05-stop-stack.ps1` | Stop (add `-RemoveData` to wipe volumes) |

Every run is logged to `logs\`. Troubleshooting: see the HTML guide, section 9.
