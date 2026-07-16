[CmdletBinding()]
param(
    [string]$CatalogPath,
    [string]$OutputPath,
    [switch]$Apply,
    [switch]$ForceOverwrite
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($CatalogPath)) {
    $CatalogPath = Join-Path -Path $PSScriptRoot -ChildPath "..\registry\audits.json"
}

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path -Path $PSScriptRoot -ChildPath "..\catalog\audits-data.js"
    $usesDefaultOutputPath = $true
}
else {
    $usesDefaultOutputPath = $false
}

$resolvedCatalogPath = (Resolve-Path -LiteralPath $CatalogPath).Path
$catalog = Get-Content -LiteralPath $resolvedCatalogPath -Raw | ConvertFrom-Json
$catalogJson = $catalog | ConvertTo-Json -Depth 20 -Compress
$outputText = "window.AUDIT_CATALOG = $catalogJson;"
$resolvedOutputPath = [System.IO.Path]::GetFullPath($OutputPath)

Write-Output "Audit catalog data export plan"
Write-Output "- catalog: $resolvedCatalogPath"
Write-Output "- output: $resolvedOutputPath"
Write-Output "- mode: $(if ($Apply) { 'apply' } else { 'dry-run' })"

if (-not $Apply) {
    Write-Output "Dry-run only. Re-run with -Apply to refresh the browser data artifact."
    return
}

if ($usesDefaultOutputPath) {
    & (Join-Path -Path $PSScriptRoot -ChildPath "ensure-safe-output-destination.ps1") `
        -ProjectPath (Join-Path -Path $PSScriptRoot -ChildPath "..") `
        -DestinationPath $resolvedOutputPath `
        -AllowTrackedDestination `
        -AllowExistingFile
}
else {
    & (Join-Path -Path $PSScriptRoot -ChildPath "ensure-safe-output-destination.ps1") `
        -ProjectPath (Join-Path -Path $PSScriptRoot -ChildPath "..") `
        -DestinationPath $resolvedOutputPath `
        -ForceOverwrite:$ForceOverwrite
}

$outputDirectory = Split-Path -Path $resolvedOutputPath -Parent
New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null
[System.IO.File]::WriteAllText($resolvedOutputPath, $outputText + [Environment]::NewLine, [System.Text.Encoding]::UTF8)
Write-Output "Applied audit catalog browser data export."
