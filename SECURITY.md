# Security & Privacy Policy

## Strictly Read-Only

`win-health` is designed as a **100% read-only diagnostic utility**:

- It does **not** modify the Windows Registry, services, scheduled tasks, or user files.
- It does **not** download remote code or send hardware data anywhere over the network.
- All generated HTML/JSON reports stay strictly local in `reports/` (git-ignored by default).
- Serial numbers are masked or omitted in exported reports by default.

An automated check in `tests/validate_repo.py` verifies that no destructive cmdlets (such as `Remove-ItemProperty`, `Set-Service`, `Disable-ScheduledTask`, `New-ItemProperty`, or `Remove-AppxPackage`) appear in `src/`.

## Reporting a Bug or Security Issue

If you notice a command that unexpectedly alters system state or leaks sensitive identifiers, please open a **GitHub Security Advisory** or an issue labeled `security`.
