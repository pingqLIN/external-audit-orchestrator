[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath,

    [string[]]$DestinationPath = @()
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Assert-NotReparsePoint {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Message
    )

    if (Test-Path -LiteralPath $Path) {
        $item = Get-Item -LiteralPath $Path -Force
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw "$Message`: $Path"
        }
    }
}

$resolvedProjectPath = (Resolve-Path -LiteralPath $ProjectPath).Path
$artifactRoot = [System.IO.Path]::GetFullPath((Join-Path -Path $resolvedProjectPath -ChildPath ".audit"))
$artifactRootPrefix = $artifactRoot + [System.IO.Path]::DirectorySeparatorChar
$ignorePath = Join-Path -Path $artifactRoot -ChildPath ".gitignore"
$trackedPathHelper = Join-Path -Path $PSScriptRoot -ChildPath "test-git-path-tracked.ps1"

& git -C $resolvedProjectPath rev-parse --is-inside-work-tree *> $null
$isGitRepository = $LASTEXITCODE -eq 0

# Complete all non-mutating confinement, link, and ownership checks before creating .audit or its sentinel.
Assert-NotReparsePoint -Path $artifactRoot -Message "Audit artifact root must not be a link or reparse point"
$validatedDestinations = @()
foreach ($destination in $DestinationPath) {
    $fullDestination = [System.IO.Path]::GetFullPath($destination)
    if (-not $fullDestination.StartsWith($artifactRootPrefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Audit artifact destination escapes .audit: $fullDestination"
    }

    Assert-NotReparsePoint -Path $fullDestination -Message "Audit artifact destination must not be a link or reparse point"
    $currentDirectory = Split-Path -Path $fullDestination -Parent
    while ($currentDirectory.StartsWith($artifactRootPrefix, [StringComparison]::OrdinalIgnoreCase) -or
        $currentDirectory.Equals($artifactRoot, [StringComparison]::OrdinalIgnoreCase)) {
        Assert-NotReparsePoint -Path $currentDirectory -Message "Audit artifact destination traverses a link or reparse point"
        if ($currentDirectory.Equals($artifactRoot, [StringComparison]::OrdinalIgnoreCase)) {
            break
        }
        $currentDirectory = Split-Path -Path $currentDirectory -Parent
    }

    $relativeDestination = [System.IO.Path]::GetRelativePath($resolvedProjectPath, $fullDestination).Replace("\", "/")
    if ($isGitRepository) {
        $isTracked = & $trackedPathHelper -ProjectPath $resolvedProjectPath -RelativePath $relativeDestination
        if ($isTracked) {
            throw "Audit artifact destination is already tracked and cannot be overwritten safely: $relativeDestination"
        }
    }
    $validatedDestinations += [pscustomobject]@{ full_path = $fullDestination; relative_path = $relativeDestination }
}

$ignoreExists = Test-Path -LiteralPath $ignorePath -PathType Leaf
if ($isGitRepository -and -not $ignoreExists) {
    $ignoreIsTracked = & $trackedPathHelper -ProjectPath $resolvedProjectPath -RelativePath ".audit/.gitignore"
    if ($ignoreIsTracked) {
        throw "Audit artifact sentinel is tracked but missing from the worktree; refusing to recreate user-deleted content: .audit/.gitignore"
    }
}

if ($isGitRepository -and $ignoreExists) {
    foreach ($relativePath in @(".audit/.gitignore", ".audit/.audit-isolation-probe") + @($validatedDestinations.relative_path)) {
        & git -C $resolvedProjectPath check-ignore -q --no-index -- $relativePath
        if ($LASTEXITCODE -ne 0) {
            throw "Audit artifact isolation is not fail-closed for '$relativePath'. Update .audit/.gitignore or the repository ignore policy to cover all .audit content before generating audit artifacts."
        }
    }
}

# Mutation starts only after preflight succeeds.
if (-not (Test-Path -LiteralPath $artifactRoot)) {
    New-Item -ItemType Directory -Path $artifactRoot | Out-Null
}
if (-not $ignoreExists) {
    [System.IO.File]::WriteAllText($ignorePath, "*`n", [System.Text.Encoding]::UTF8)
}

if ($isGitRepository) {
    foreach ($relativePath in @(".audit/.gitignore", ".audit/.audit-isolation-probe") + @($validatedDestinations.relative_path)) {
        & git -C $resolvedProjectPath check-ignore -q --no-index -- $relativePath
        if ($LASTEXITCODE -ne 0) {
            throw "Audit artifact isolation verification failed for '$relativePath'."
        }
    }
}
