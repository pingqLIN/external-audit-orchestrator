[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$AuditId,

    [Parameter(Mandatory = $true)]
    [ValidateSet("enabled", "disabled", "default")]
    [string]$State,

    [Parameter(Mandatory = $true)]
    [string]$TargetProject,

    [string]$CatalogPath,
    [string]$StatePath,
    [switch]$Apply,
    [switch]$ForceOverwrite
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Initialize-AuditArtifactRoot {
    param([Parameter(Mandatory = $true)][string]$ProjectPath, [string[]]$DestinationPath = @())
    & (Join-Path -Path $PSScriptRoot -ChildPath "ensure-audit-artifact-isolation.ps1") -ProjectPath $ProjectPath -DestinationPath $DestinationPath
}

if ([string]::IsNullOrWhiteSpace($CatalogPath)) {
    $CatalogPath = Join-Path -Path $PSScriptRoot -ChildPath "..\registry\audits.json"
}

$resolvedTargetProject = (Resolve-Path -LiteralPath $TargetProject).Path
$resolvedCatalogPath = (Resolve-Path -LiteralPath $CatalogPath).Path
$catalog = Get-Content -LiteralPath $resolvedCatalogPath -Raw | ConvertFrom-Json
if (@($catalog.audits | Where-Object { $_.id -eq $AuditId }).Count -ne 1) {
    throw "Unknown or duplicate audit id: $AuditId"
}

if ([string]::IsNullOrWhiteSpace($StatePath)) {
    $StatePath = Join-Path -Path $resolvedTargetProject -ChildPath ".audit\config\audit-paths.json"
    $usesDefaultStatePath = $true
}
else {
    $usesDefaultStatePath = $false
}

$resolvedStatePath = [System.IO.Path]::GetFullPath($StatePath)
if (-not $usesDefaultStatePath) {
    & (Join-Path -Path $PSScriptRoot -ChildPath "ensure-safe-output-destination.ps1") `
        -ProjectPath $resolvedTargetProject `
        -DestinationPath $resolvedStatePath `
        -AllowExistingFile
}
$overrides = [ordered]@{}
if (Test-Path -LiteralPath $resolvedStatePath) {
    $existing = Get-Content -LiteralPath $resolvedStatePath -Raw | ConvertFrom-Json
    $existingProperties = @($existing.PSObject.Properties.Name)
    if (@($existingProperties | Where-Object { $_ -notin @("version", "overrides") }).Count -gt 0 -or
        @(@("version", "overrides") | Where-Object { $existingProperties -notcontains $_ }).Count -gt 0 -or
        $existing.version -ne 1 -or -not ($existing.overrides -is [pscustomobject])) {
        throw "Existing audit path state is malformed; repair it before applying an update."
    }
    $catalogIds = @($catalog.audits | ForEach-Object { [string]$_.id })
    foreach ($property in $existing.overrides.PSObject.Properties) {
        $value = [string]$property.Value
        if ($catalogIds -notcontains $property.Name -or $value -notin @("enabled", "disabled")) {
            throw "Existing audit path state contains an unknown id or invalid value: $($property.Name)"
        }
        $overrides[$property.Name] = $value
    }
}

if ($State -eq "default") {
    $overrides.Remove($AuditId)
}
else {
    $overrides[$AuditId] = $State
}

$stateDocument = [ordered]@{
    version = 1
    overrides = $overrides
}
$stateJson = $stateDocument | ConvertTo-Json -Depth 8

Write-Output "Audit path state plan"
Write-Output "- audit_id: $AuditId"
Write-Output "- state: $State"
Write-Output "- state_path: $resolvedStatePath"
Write-Output "- mode: $(if ($Apply) { 'apply' } else { 'dry-run' })"

if (-not $Apply) {
    Write-Output "Dry-run only. Re-run with -Apply to write the local state file."
    return
}

$stateDirectory = Split-Path -Path $resolvedStatePath -Parent
$auditRootPrefix = [System.IO.Path]::GetFullPath((Join-Path -Path $resolvedTargetProject -ChildPath ".audit")) + [System.IO.Path]::DirectorySeparatorChar
if ($resolvedStatePath.StartsWith($auditRootPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    Initialize-AuditArtifactRoot -ProjectPath $resolvedTargetProject -DestinationPath $resolvedStatePath
}
else {
    & (Join-Path -Path $PSScriptRoot -ChildPath "ensure-safe-output-destination.ps1") `
        -ProjectPath $resolvedTargetProject `
        -DestinationPath $resolvedStatePath `
        -ForceOverwrite:$ForceOverwrite
}
New-Item -ItemType Directory -Force -Path $stateDirectory | Out-Null
[System.IO.File]::WriteAllText($resolvedStatePath, $stateJson + [Environment]::NewLine, [System.Text.Encoding]::UTF8)
Write-Output "Applied audit path state."
