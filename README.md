<div align="center">

<img src="assets/banner.svg" alt="win-health — Read-only Windows Battery, SSD, RAM and Startup Health Analyzer" width="100%" />

<br />

<p>
  <a href="https://github.com/actionboult/win-health/releases/latest"><img src="https://img.shields.io/github/v/release/actionboult/win-health?style=for-the-badge&color=34D399&label=Release" alt="Latest Release" /></a>
  <a href="https://github.com/actionboult/win-health/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/actionboult/win-health/ci.yml?branch=main&style=for-the-badge&logo=githubactions&logoColor=white&label=CI" alt="CI Status" /></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0078D4?style=for-the-badge&logo=windows&logoColor=white" alt="Windows 10 and 11" />
  <img src="https://img.shields.io/badge/PowerShell-5.1%2B-38BDF8?style=for-the-badge&logo=powershell&logoColor=0B1220" alt="PowerShell 5.1+" />
  <img src="https://img.shields.io/badge/Mode-100%25%20Read--Only-34D399?style=for-the-badge" alt="100% Read-Only" />
  <img src="https://img.shields.io/badge/License-MIT-1E293B?style=for-the-badge" alt="MIT License" />
</p>

<p>
  <strong>Check your laptop's real battery wear, SSD health, RAM hogs, startup impact &amp; stability in one click.</strong><br />
  Generates a sleek offline HTML dashboard — zero installs, zero telemetry, zero system changes.
</p>

<p>
  <a href="https://github.com/actionboult/win-health/releases/latest/download/win-health-v1.0.0.zip"><img src="https://img.shields.io/badge/%E2%AC%87%20Download%20win--health-v1.0.0%20(.zip)-0078D4?style=for-the-badge" alt="Download win-health v1.0.0 ZIP" /></a>
  &nbsp;
  <a href="https://github.com/actionboult/win-health/releases/latest"><img src="https://img.shields.io/badge/All%20Releases-GitHub-1E293B?style=for-the-badge&logo=github&logoColor=white" alt="View Releases" /></a>
</p>

<p>
  <a href="#download">Download</a> &nbsp;&bull;&nbsp;
  <a href="#what-it-checks">What It Checks</a> &nbsp;&bull;&nbsp;
  <a href="#how-it-works">How It Works</a> &nbsp;&bull;&nbsp;
  <a href="#quick-start">Quick Start</a> &nbsp;&bull;&nbsp;
  <a href="#health-score">Health Score</a> &nbsp;&bull;&nbsp;
  <a href="#privacy-and-safety">Privacy</a> &nbsp;&bull;&nbsp;
  <a href="#faq">FAQ</a>
</p>

</div>

---

## Download

Grab the ready-to-run package from [**GitHub Releases**](https://github.com/actionboult/win-health/releases/latest) — no installation or compiling needed:

| Package | Link | Notes |
| :--- | :--- | :--- |
| **Ready-to-run ZIP (`v1.0.0`)** | [`win-health-v1.0.0.zip`](https://github.com/actionboult/win-health/releases/latest/download/win-health-v1.0.0.zip) | Extract and double-click **`win-health.bat`** *(Run as Admin for SSD SMART counters)* |
| **Latest `main` branch** | [`Source ZIP`](https://github.com/actionboult/win-health/archive/refs/heads/main.zip) | Always reflects newest commits |

---

## Why `win-health`?

Checking laptop health on Windows usually means juggling `powercfg`, Task Manager, Event Viewer, Disk Management, and questionable "PC booster" downloads.

**`win-health` puts everything into one crisp, offline HTML dashboard:**

- **100% read-only:** Never modifies registry keys, services, tasks, or your personal files (enforced by CI).
- **Zero external dependencies:** Uses only built-in PowerShell (`5.1+`/`7+`) and Windows `powercfg`.
- **Actionable advice:** Turns raw mWh, SMART wear, and event IDs into plain-English recommendations.
- **Sister project to [`win-clean`](https://github.com/actionboult/win-clean):** Diagnose first with `win-health`, then safely clean trackers and bloat with `win-clean`.

---

## How It Works

<div align="center">
  <img src="assets/workflow.svg" alt="4-step read-only analysis flow: Read Battery Report, Inspect Hardware, Score and Diagnose, Open HTML Report" width="100%" />
</div>

---

## What It Checks

| Area | Metrics Collected | Notes |
| :--- | :--- | :--- |
| **Battery Health** | Design vs. Full Charge capacity (mWh), health %, wear %, cycle count, chemistry, manufacturer, rating (`Excellent` / `Good` / `Fair` / `Replace Soon`) | Uses built-in `powercfg /batteryreport /xml`; gracefully skips on desktops/VMs |
| **Storage & SSD** | Drive model, NVMe/SATA bus, health status, free-space %, low-space alerts (`<15%` / `<10%`), plus SMART wear %, temp (°C), errors & power-on hours | SMART counters require Administrator privileges & controller support |
| **Memory (RAM)** | Total / used / free GB, usage %, physical DIMM slots/speed/manufacturer, pagefile usage, **top 8 memory-hungry processes** | Grouped by process name (e.g., all `msedge` tabs summed) |
| **CPU & System** | Laptop model/manufacturer, Windows version/build, CPU cores/threads/load, BIOS release date, active power plan, **uptime (days)** | Warns when uptime exceeds 7 / 14 days without a full restart |
| **Startup & Stability** | All Registry Run & Startup folder entries (searchable in the HTML report), **30-day unexpected shutdowns** (Event ID 41) & **critical disk errors** | Event log checks unlock when run as Administrator |

---

## Quick Start

### Option 1: Double-Click Launcher *(Easiest)*

1. Clone or download this repository.
2. Double-click **`win-health.bat`** *(right-click → Run as administrator to unlock SSD SMART wear %, temperature & 30-day event checks)*.
3. Your interactive HTML report opens automatically in your browser!

### Option 2: PowerShell CLI

```powershell
# Scan and open the offline HTML dashboard (default)
.\src\Invoke-WinHealth.ps1

# Save both HTML and raw JSON reports without auto-opening
.\src\Invoke-WinHealth.ps1 -Html -Json -NoOpen

# Try the dashboard immediately with sample laptop data (no hardware scan)
.\src\Invoke-WinHealth.ps1 -SampleDemo

# Save reports to a custom folder
.\src\Invoke-WinHealth.ps1 -Html -Json -OutputDir "$env:USERPROFILE\Desktop\LaptopReports"
```

---

## Health Score

Every scan calculates a transparent **0–100 Health Score** (`Grade A–F`) based on:

- **Battery wear** (below `85%`, `70%`, or `50%` of factory capacity)
- **Drive health status, SSD wear & temperature** (`≥50%` / `≥80%` wear, `≥70 °C`)
- **Free disk space** (warns below `15%` and `10%` — SSDs slow down when full)
- **Current RAM pressure** (`≥80%` / `≥90%`)
- **Uptime & startup load** (7+ / 14+ days without restart, 8+ / 12+ startup apps)
- **30-day stability events** (repeated unexpected shutdowns, critical disk errors)

---

## Privacy & Safety

- All HTML and JSON reports stay strictly local inside `reports/` (git-ignored by default so you never accidentally commit your hardware info).
- No CDNs, external fonts, analytics, or network calls inside the generated HTML dashboard — works 100% offline.
- Automated guardrails in [`tests/validate_repo.py`](tests/validate_repo.py) block destructive PowerShell cmdlets (`Remove-Item`, `Set-Service`, `New-ItemProperty`, `Disable-ScheduledTask`, `Remove-AppxPackage`).

---

## Repository Structure

```text
win-health/
├── win-health.bat                  # Double-click Windows launcher
├── assets/
│   ├── banner.svg                  # Vector hero banner
│   └── workflow.svg                # 4-step pipeline visual
├── examples/
│   └── sample-report.json          # Realistic sample data for -SampleDemo
├── src/
│   ├── Invoke-WinHealth.ps1        # Main CLI entry point
│   ├── WinHealth.Common.psm1       # Read-only hardware collectors & scoring engine
│   ├── Render-HtmlReport.ps1       # Safe JSON -> offline HTML injector
│   └── report-template.html        # Zero-dependency interactive dashboard template
├── tests/
│   └── validate_repo.py            # Read-only guardrail, JSON, SVG & PS structure validator
├── .github/
│   ├── workflows/ci.yml            # Ubuntu validator + Windows PowerShell AST/Lint CI
│   ├── ISSUE_TEMPLATE/
│   └── PULL_REQUEST_TEMPLATE.md
├── CHANGELOG.md
├── CONTRIBUTING.md
├── SECURITY.md
└── LICENSE                         # MIT
```

---

## FAQ

<details>
<summary><strong>Why do SSD wear %, temperature, or 30-day events say "Run as Admin"?</strong></summary>

<br />

Windows restricts `Get-StorageReliabilityCounter` (SMART counters) and the `System` Event Log to elevated Administrator sessions. Running `win-health.bat` normally still scans battery health, free space, RAM, CPU, uptime, and startup apps!

</details>

<details>
<summary><strong>Why does my laptop show more than 100% battery health?</strong></summary>

<br />

Newer laptop batteries occasionally ship slightly above their rated factory design capacity (e.g., 57,400 mWh vs. 57,000 mWh rated), so `win-health` reports the real ratio and notes it honestly.

</details>

<details>
<summary><strong>Does it work on desktops or VMs without a battery?</strong></summary>

<br />

Yes — `win-health` detects `hasBattery: false` cleanly and still scores your drives, free space, RAM, uptime, startup apps, and system events.

</details>

---

## Verification

```bash
python3 tests/validate_repo.py
```

## License

Released under the [MIT License](LICENSE).
