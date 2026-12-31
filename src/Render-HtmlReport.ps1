#Requires -Version 5.1
<#
.SYNOPSIS
    Renders a win-health report object into a self-contained offline HTML file.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [object]$Report,

    [Parameter(Mandatory = $true)]
    [string]$OutputPath,

    [string]$TemplatePath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $TemplatePath) {
    $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
    $TemplatePath = Join-Path -Path $scriptRoot -ChildPath 'report-template.html'
}

if (-not (Test-Path -LiteralPath $TemplatePath)) {
    throw "HTML report template not found: $TemplatePath"
}

$template = Get-Content -LiteralPath $TemplatePath -Raw -Encoding UTF8
$json = $Report | ConvertTo-Json -Depth 8 -Compress
# Escape </script> sequences defensively before embedding in a <script> tag.
$safeJson = $json -replace '</', '<\/'

$html = $template.Replace('__WINHEALTH_DATA_JSON__', $safeJson)

$parentDir = Split-Path -Parent $OutputPath
if ($parentDir -and -not (Test-Path -LiteralPath $parentDir)) {
    New-Item -ItemType Directory -Path $parentDir -Force | Out-Null
}

Set-Content -LiteralPath $OutputPath -Value $html -Encoding UTF8
return $OutputPath
