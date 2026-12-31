# Changelog

All notable changes to `win-health` are documented in this file.

## [1.0.0] - 2026-12-31

### Added
- Strictly read-only Windows battery & laptop health analyzer (`src/WinHealth.Common.psm1`, `src/Invoke-WinHealth.ps1`).
- Battery diagnostics via `powercfg /batteryreport /xml` (health %, design vs. full charge capacity, cycle count, chemistry, manufacturer, rating).
- Storage/SSD diagnostics via `Get-PhysicalDisk`, `Get-StorageReliabilityCounter` (Admin/supported drives), and logical volume free-space checks.
- RAM & top process analyzer (`Win32_PhysicalMemory`, pagefile usage, top 8 RAM consumers).
- CPU, uptime, BIOS, active power plan, startup apps audit, and 30-day critical event check (Event ID 41 / disk errors).
- Weighted 0–100 Health Score with plain-English actionable recommendations.
- Zero-dependency, offline HTML dashboard report generator (`src/report-template.html` + `src/Render-HtmlReport.ps1`) and JSON exporter.
- Interactive launcher (`win-health.bat`), sample demo mode (`-SampleDemo`), automated read-only validator (`tests/validate_repo.py`), and GitHub Actions CI.
