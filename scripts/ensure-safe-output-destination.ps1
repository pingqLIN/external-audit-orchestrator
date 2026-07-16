[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath,

    [Parameter(Mandatory = $true)]
    [string]$DestinationPath,

    [switch]$ForceOverwrite,

    [switch]$AllowTrackedDestination,

    [switch]$AllowExistingFile
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$resolvedProjectPath = (Resolve-Path -LiteralPath $ProjectPath).Path
$fullDestination = [System.IO.Path]::GetFullPath($DestinationPath)
$currentDirectory = Split-Path -Path $fullDestination -Parent
while (-not [string]::IsNullOrWhiteSpace($currentDirectory)) {
    if (Test-Path -LiteralPath $currentDirectory) {
        $directoryItem = Get-Item -LiteralPath $currentDirectory -Force
        if (($directoryItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw "Output destination traverses a link or reparse point: $currentDirectory"
        }
    }
    $parentDirectory = Split-Path -Path $currentDirectory -Parent
    if ($parentDirectory -eq $currentDirectory) {
        break
    }
    $currentDirectory = $parentDirectory
}

$projectPrefix = $resolvedProjectPath + [System.IO.Path]::DirectorySeparatorChar
if ($fullDestination.StartsWith($projectPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    $relativeDestination = [System.IO.Path]::GetRelativePath($resolvedProjectPath, $fullDestination).Replace("\", "/")
    $isTracked = & (Join-Path -Path $PSScriptRoot -ChildPath "test-git-path-tracked.ps1") -ProjectPath $resolvedProjectPath -RelativePath $relativeDestination
    if ($isTracked -and -not $AllowTrackedDestination) {
        throw "Output destination is already tracked and cannot be overwritten safely: $relativeDestination"
    }
}

if (-not (Test-Path -LiteralPath $fullDestination)) {
    return
}

$destinationItem = Get-Item -LiteralPath $fullDestination -Force
if (($destinationItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
    throw "Output destination must not be a link or reparse point: $fullDestination"
}
if ($destinationItem.PSIsContainer) {
    throw "Output destination is an existing directory: $fullDestination"
}
if ($AllowExistingFile) {
    return
}
if (-not $ForceOverwrite) {
    throw "Output destination already exists. Use -ForceOverwrite to preserve a backup and replace it: $fullDestination"
}

$backupPath = "$fullDestination.bak-$((Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmssfff'))"
Copy-Item -LiteralPath $fullDestination -Destination $backupPath
