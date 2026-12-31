#Requires -Version 5.1
<#
.SYNOPSIS
    win-health: Strictly read-only Windows battery, SSD, RAM, CPU, and startup health analyzer.

.PARAMETER Html
    Generate an interactive offline HTML dashboard report (enabled by default when no format flags are set).

.PARAMETER Json
    Also save raw JSON diagnostics alongside the HTML report.

.PARAMETER NoOpen
    Do not automatically open the generated HTML report in the default browser.

.PARAMETER OutputDir
    Directory where reports are saved (default: ./reports).

.PARAMETER SampleDemo
    Generate a realistic demo report from examples/sample-report.json without scanning local hardware.

.EXAMPLE
    .\src\Invoke-WinHealth.ps1
    Scans your laptop, prints a crisp health summary, and opens the HTML dashboard.

.EXAMPLE
    .\src\Invoke-WinHealth.ps1 -Html -Json -NoOpen
    Saves both HTML and JSON reports quietly under .\reports\.
#>

[CmdletBinding()]
param(
    [switch]$Html,
    [switch]$Json,
    [switch]$NoOpen,
    [string]$OutputDir,
    [switch]$SampleDemo
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = Split-Path -Parent $scriptRoot

if (-not $OutputDir) {
    $OutputDir = Join-Path -Path $repoRoot -ChildPath 'reports'
}

# Default to generating HTML if neither -Html nor -Json was explicitly specified
if (-not $Html -and -not $Json) {
    $Html = $true
}

Import-Module (Join-Path -Path $scriptRoot -ChildPath 'WinHealth.Common.psm1') -Force

Write-Host ''
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host '  win-health  |  Battery & Laptop Health Analyzer' -ForegroundColor Cyan
Write-Host '  100% Read-Only  |  Offline HTML Report  |  No Changes Made' -ForegroundColor DarkCyan
Write-Host '============================================================' -ForegroundColor Cyan

if ($SampleDemo) {
    $samplePath = Join-Path -Path $repoRoot -ChildPath 'examples\sample-report.json'
    if (-not (Test-Path -LiteralPath $samplePath)) {
        Write-Host "Sample data file not found: $samplePath" -ForegroundColor Red
        exit 1
    }
    $report = Get-Content -LiteralPath $samplePath -Raw -Encoding UTF8 | ConvertFrom-Json
    Write-Host '[DEMO] Loaded sample laptop report data.' -ForegroundColor Yellow
}
else {
    $isAdmin = Test-WinHealthAdmin
    if ($isAdmin) {
        Write-Host '[INFO] Running as Administrator (SMART SSD wear & 30-day event checks enabled).' -ForegroundColor Green
    }
    else {
        Write-Host '[INFO] Running as Standard User (run as Admin to unlock SSD SMART wear & event counts).' -ForegroundColor Yellow
    }

    Write-Host '[1/5] Reading battery report (powercfg)...' -ForegroundColor Gray
    $battery = Get-WinHealthBattery

    Write-Host '[2/5] Checking SSD/HDD health & drive free space...' -ForegroundColor Gray
    $storage = Get-WinHealthStorage -IsAdmin $isAdmin

    Write-Host '[3/5] Inspecting RAM usage & top processes...' -ForegroundColor Gray
    $memory = Get-WinHealthMemory

    Write-Host '[4/5] Gathering CPU, OS, uptime & power plan...' -ForegroundColor Gray
    $system = Get-WinHealthSystem

    Write-Host '[5/5] Auditing startup apps & stability events...' -ForegroundColor Gray
    $diagnostics = Get-WinHealthStartupAndEvents -IsAdmin $isAdmin

    $report = [PSCustomObject]@{
        schemaVersion = '1.0.0'
        generatedAt   = (Get-Date).ToString('o')
        isAdmin       = $isAdmin
        isDemo        = $false
        system        = $system
        battery       = $battery
        storage       = $storage
        memory        = $memory
        diagnostics   = $diagnostics
        health        = $null
    }

    $report.health = Get-WinHealthScoreAndTips -Report $report
}

# Print crisp terminal summary
$scoreColor = if ($report.health.score -ge 85) { 'Green' } elseif ($report.health.score -ge 65) { 'Yellow' } else { 'Red' }
Write-Host ''
Write-Host "  Health Score : $($report.health.score)/100 (Grade $($report.health.grade) - $($report.health.label))" -ForegroundColor $scoreColor
if ($report.battery.hasBattery) {
    $cyclesText = if ($null -ne $report.battery.cycleCount) { " | $($report.battery.cycleCount) cycles" } else { '' }
    Write-Host "  Battery      : $($report.battery.healthPercent)% ($($report.battery.rating))$cyclesText" -ForegroundColor White
}
else {
    Write-Host '  Battery      : No battery detected' -ForegroundColor DarkGray
}
Write-Host "  RAM          : $($report.memory.usedGB) / $($report.memory.totalGB) GB ($($report.memory.usedPercent)% used)" -ForegroundColor White
Write-Host "  Uptime       : $($report.system.uptimeDays) days | Startup apps: $($report.diagnostics.startupCount)" -ForegroundColor White

if (-not (Test-Path -LiteralPath $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

if ($Json) {
    $jsonPath = Join-Path -Path $OutputDir -ChildPath "health-report-$stamp.json"
    $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
    Write-Host ''
    Write-Host "[OK] Saved JSON report : $jsonPath" -ForegroundColor Green
}

if ($Html) {
    $htmlPath = Join-Path -Path $OutputDir -ChildPath "health-report-$stamp.html"
    $renderer = Join-Path -Path $scriptRoot -ChildPath 'Render-HtmlReport.ps1'
    & $renderer -Report $report -OutputPath $htmlPath | Out-Null
    Write-Host "[OK] Saved HTML report : $htmlPath" -ForegroundColor Green

    if (-not $NoOpen) {
        try {
            Start-Process -FilePath $htmlPath
        }
        catch {
            Write-Host "[WARN] Open the HTML report manually in your browser: $htmlPath" -ForegroundColor Yellow
        }
    }
}

Write-Host ''
