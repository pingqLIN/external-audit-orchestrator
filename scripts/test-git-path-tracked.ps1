[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath,

    [Parameter(Mandatory = $true)]
    [string]$RelativePath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$normalizedRelativePath = $RelativePath.Replace("\", "/")
$trackedPaths = @(& git -c core.quotePath=false -C $ProjectPath ls-files 2>&1)
if ($LASTEXITCODE -ne 0) {
    throw "Unable to enumerate tracked files for destination validation."
}

$ignoreCaseText = [string](& git -C $ProjectPath config --bool core.ignorecase 2>$null)
$ignoreCase = if ([string]::IsNullOrWhiteSpace($ignoreCaseText)) {
    [System.OperatingSystem]::IsWindows()
}
else {
    $ignoreCaseText.Trim() -eq "true"
}

if ($ignoreCase) {
    Write-Output ([bool]($trackedPaths -icontains $normalizedRelativePath))
}
else {
    Write-Output ([bool]($trackedPaths -ccontains $normalizedRelativePath))
}
