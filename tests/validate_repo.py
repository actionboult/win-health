#!/usr/bin/env python3
"""Validator for win-health: enforces strictly read-only guardrails, offline HTML, JSON schema, SVG XML, and PS structure."""

from __future__ import annotations

import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent

REQUIRED_FILES = [
    "README.md",
    "CHANGELOG.md",
    "LICENSE",
    "CONTRIBUTING.md",
    "SECURITY.md",
    ".gitignore",
    "win-health.bat",
    "assets/banner.svg",
    "assets/workflow.svg",
    "examples/sample-report.json",
    "src/WinHealth.Common.psm1",
    "src/Render-HtmlReport.ps1",
    "src/Invoke-WinHealth.ps1",
    "src/report-template.html",
    ".github/workflows/ci.yml",
    ".github/PULL_REQUEST_TEMPLATE.md",
    ".github/ISSUE_TEMPLATE/bug_report.yml",
    ".github/ISSUE_TEMPLATE/feature_request.yml",
    ".github/ISSUE_TEMPLATE/config.yml",
]

FORBIDDEN_PS_CMDLETS = [
    "Remove-Item",
    "Remove-ItemProperty",
    "New-ItemProperty",
    "Set-ItemProperty",
    "Set-Service",
    "Stop-Service",
    "Disable-ScheduledTask",
    "Unregister-ScheduledTask",
    "Remove-AppxPackage",
    "Remove-AppxProvisionedPackage",
    "Invoke-WebRequest",
    "Invoke-RestMethod",
]


def strip_ps_comments_and_strings(text: str) -> str:
    text = re.sub(r"<#.*?#>", "", text, flags=re.DOTALL)
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == "#":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if ch == "'":
            i += 1
            while i < n:
                if text[i] == "'":
                    if i + 1 < n and text[i + 1] == "'":
                        i += 2
                        continue
                    i += 1
                    break
                i += 1
            out.append("''")
            continue
        if ch == '"':
            i += 1
            while i < n:
                if text[i] == "`" and i + 1 < n:
                    i += 2
                    continue
                if text[i] == '"':
                    i += 1
                    break
                i += 1
            out.append('""')
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def validate_required_files(errors: list[str]) -> None:
    for rel in REQUIRED_FILES:
        if not (REPO_ROOT / rel).is_file():
            errors.append(f"Missing required file: {rel}")


def validate_powershell(errors: list[str]) -> None:
    ps_files = sorted((REPO_ROOT / "src").glob("*.ps*1"))
    if not ps_files:
        errors.append("No PowerShell files found in src/")
        return

    for path in ps_files:
        raw = path.read_text(encoding="utf-8")
        cleaned = strip_ps_comments_and_strings(raw)

        for open_c, close_c, label in [("{", "}", "braces"), ("(", ")", "parentheses")]:
            diff = cleaned.count(open_c) - cleaned.count(close_c)
            if diff != 0:
                errors.append(f"{path.relative_to(REPO_ROOT)}: unbalanced {label} (diff={diff})")

        for bad in FORBIDDEN_PS_CMDLETS:
            if re.search(rf"\b{re.escape(bad)}\b", cleaned, flags=re.IGNORECASE):
                errors.append(f"READ-ONLY VIOLATION: {path.relative_to(REPO_ROOT)} uses forbidden cmdlet {bad}")

        for bad_op, pat in [("??", r"\?\?"), ("?.", r"\?\.")]:
            if re.search(pat, cleaned):
                errors.append(f"{path.relative_to(REPO_ROOT)}: contains PS7-only operator {bad_op}")

    mod_path = REPO_ROOT / "src" / "WinHealth.Common.psm1"
    inv_path = REPO_ROOT / "src" / "Invoke-WinHealth.ps1"
    if mod_path.is_file() and inv_path.is_file():
        mod_text = mod_path.read_text(encoding="utf-8")
        inv_text = inv_path.read_text(encoding="utf-8")
        defined = set(re.findall(r"^\s*function\s+([A-Za-z0-9\-]+)\s*\{", mod_text, flags=re.MULTILINE))
        export_m = re.search(r"Export-ModuleMember\s+-Function\s+@\((.*?)\)", mod_text, flags=re.DOTALL)
        if not export_m:
            errors.append("src/WinHealth.Common.psm1 missing Export-ModuleMember")
        else:
            exported = set(re.findall(r"'([A-Za-z0-9\-]+)'", export_m.group(1)))
            missing_def = exported - defined
            if missing_def:
                errors.append(f"Exported but undefined functions: {sorted(missing_def)}")
            called = set(re.findall(r"\b((?:Test|Get)-WinHealth[A-Za-z0-9]*)\b", inv_text))
            missing_exp = called - exported
            if missing_exp:
                errors.append(f"Called in Invoke-WinHealth.ps1 but not exported: {sorted(missing_exp)}")


def validate_html_template(errors: list[str]) -> None:
    tpl = REPO_ROOT / "src" / "report-template.html"
    if not tpl.is_file():
        return
    html = tpl.read_text(encoding="utf-8")
    if "__WINHEALTH_DATA_JSON__" not in html:
        errors.append("src/report-template.html missing __WINHEALTH_DATA_JSON__ placeholder")
    if re.search(r"""<(?:script|link|img)[^>]+(?:src|href)\s*=\s*["']https?://""", html, flags=re.IGNORECASE):
        errors.append("OFFLINE VIOLATION: src/report-template.html references external http(s) resource")


def validate_sample_json(errors: list[str]) -> None:
    sample = REPO_ROOT / "examples" / "sample-report.json"
    if not sample.is_file():
        return
    try:
        data = json.loads(sample.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        errors.append(f"Invalid JSON in examples/sample-report.json: {exc}")
        return
    for key in ("schemaVersion", "generatedAt", "system", "battery", "storage", "memory", "diagnostics", "health"):
        if key not in data:
            errors.append(f"examples/sample-report.json missing key: {key}")
    score = data.get("health", {}).get("score")
    if not isinstance(score, (int, float)) or not (0 <= score <= 100):
        errors.append(f"examples/sample-report.json invalid health score: {score!r}")


def validate_svgs(errors: list[str]) -> None:
    for svg in sorted((REPO_ROOT / "assets").glob("*.svg")):
        try:
            root = ET.fromstring(svg.read_text(encoding="utf-8"))
        except ET.ParseError as exc:
            errors.append(f"{svg.relative_to(REPO_ROOT)}: invalid XML ({exc})")
            continue
        if not root.tag.endswith("svg"):
            errors.append(f"{svg.relative_to(REPO_ROOT)}: root element is not <svg>")


def main() -> int:
    errors: list[str] = []
    validate_required_files(errors)
    validate_powershell(errors)
    validate_html_template(errors)
    validate_sample_json(errors)
    validate_svgs(errors)

    if errors:
        print("VALIDATION FAILED:")
        for e in errors:
            print(f"  - {e}")
        return 1

    print("VALIDATION PASSED:")
    print("  - Read-only guardrails verified (no destructive/network cmdlets)")
    print("  - Offline HTML template verified (zero external assets)")
    print("  - Sample report JSON, SVG XML & PowerShell exports verified")
    return 0


if __name__ == "__main__":
    sys.exit(main())
