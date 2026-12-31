# Contributing to `win-health`

Thank you for helping make Windows laptop diagnostics clear, fast, and privacy-respecting!

## Guiding Principles

1. **Strictly read-only:** Never add system-modifying tweaks to `win-health` (those belong in sister project [`win-clean`](https://github.com/actionboult/win-clean)).
2. **Offline & zero-dependency:** Use built-in Windows PowerShell 5.1+ cmdlets and `powercfg` — no third-party binaries or CDN links in generated HTML reports.
3. **Graceful fallbacks:** Desktops, VMs, and non-Admin runs should still produce a clean, error-free report.
4. **Actionable recommendations:** Every metric added should translate into clear, plain-English guidance.

## Local Validation

```bash
python3 tests/validate_repo.py
```

If PowerShell is available:

```powershell
Invoke-ScriptAnalyzer -Path src -Recurse -Severity Warning,Error
```
