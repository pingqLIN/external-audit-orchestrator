[CmdletBinding()]
param(
    [string]$CatalogPath,
    [string]$StatePath,
    [string]$Search = "",
    [string]$Provider = "",
    [string]$Mode = "",
    [switch]$EnabledOnly,
    [switch]$AsJson
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($CatalogPath)) {
    $CatalogPath = Join-Path -Path $PSScriptRoot -ChildPath "..\registry\audits.json"
}

$resolvedCatalogPath = (Resolve-Path -LiteralPath $CatalogPath).Path
$catalog = Get-Content -LiteralPath $resolvedCatalogPath -Raw | ConvertFrom-Json
$catalogIds = @($catalog.audits | ForEach-Object { [string]$_.id })
$overrides = @{}
if (-not [string]::IsNullOrWhiteSpace($StatePath) -and (Test-Path -LiteralPath $StatePath)) {
    $state = Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json
    $stateProperties = @($state.PSObject.Properties.Name)
    if (@($stateProperties | Where-Object { $_ -notin @("version", "overrides") }).Count -gt 0 -or
        @(@("version", "overrides") | Where-Object { $stateProperties -notcontains $_ }).Count -gt 0) {
        throw "Audit path state must contain exactly version and overrides."
    }
    if ($state.version.GetTypeCode() -notin @([TypeCode]::Int32, [TypeCode]::Int64) -or $state.version -ne 1) {
        throw "Unsupported audit path state version: $($state.version)"
    }
    if (-not ($state.overrides -is [pscustomobject])) {
        throw "Audit path state overrides must be a JSON object."
    }
    foreach ($property in $state.overrides.PSObject.Properties) {
        if ($catalogIds -notcontains $property.Name) {
            throw "Unknown audit id in path state: $($property.Name)"
        }
        $value = [string]$property.Value
        if ($value -notin @("enabled", "disabled")) {
            throw "Invalid audit path state for $($property.Name): $value"
        }
        $overrides[$property.Name] = $value
    }
}

$results = @($catalog.audits | ForEach-Object {
    $override = if ($overrides.ContainsKey($_.id)) { $overrides[$_.id] } else { "default" }
    $enabled = if ($override -eq "enabled") { $true } elseif ($override -eq "disabled") { $false } else { [bool]$_.default_enabled }
    [pscustomobject]@{
        id = $_.id
        name = $_.name
        mode = $_.mode
        path_type = $_.path_type
        provider = $_.provider
        service = $_.service
        maturity = $_.maturity
        execution_state = $_.execution_state
        default_enabled = [bool]$_.default_enabled
        requires_operator_gate = [bool]$_.requires_operator_gate
        enabled = $enabled
        state = $override
        description = $_.description
        entrypoint = $_.entrypoint
        docs = $_.docs
        capabilities = @($_.capabilities)
        tags = @($_.tags)
    }
} | Where-Object {
    $searchable = @(
        $_.id, $_.name, $_.mode, $_.path_type, $_.provider, $_.service,
        $_.description, $_.maturity, $_.execution_state, $_.entrypoint, $_.docs,
        (@($_.capabilities) -join " "), (@($_.tags) -join " ")
    ) -join " "
    ([string]::IsNullOrWhiteSpace($Search) -or $searchable.IndexOf($Search, [StringComparison]::OrdinalIgnoreCase) -ge 0) -and
    ([string]::IsNullOrWhiteSpace($Provider) -or $_.provider -eq $Provider) -and
    ([string]::IsNullOrWhiteSpace($Mode) -or $_.mode -eq $Mode) -and
    (-not $EnabledOnly -or $_.enabled)
})

if ($AsJson) {
    ConvertTo-Json -InputObject @($results) -Depth 12
}
else {
    $results
}
