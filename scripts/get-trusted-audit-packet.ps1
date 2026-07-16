[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath,

    [Parameter(Mandatory = $true)]
    [string]$PacketPath,

    [switch]$IncludeContent
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if ($PacketPath.StartsWith("\\") -or $PacketPath.StartsWith("//") -or [Uri]::IsWellFormedUriString($PacketPath, [UriKind]::Absolute)) {
    throw "Audit packet must be a local path, not a UNC, device, or URI path."
}

$resolvedProjectPath = (Resolve-Path -LiteralPath $ProjectPath).Path
$artifactRoot = [System.IO.Path]::GetFullPath((Join-Path -Path $resolvedProjectPath -ChildPath ".audit"))
$artifactRootPrefix = $artifactRoot + [System.IO.Path]::DirectorySeparatorChar
$fullPacketPath = [System.IO.Path]::GetFullPath($PacketPath)
if (-not $fullPacketPath.StartsWith($artifactRootPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Audit packet must be confined to the target project's .audit root."
}

$artifactRootItem = Get-Item -LiteralPath $artifactRoot -Force -ErrorAction Stop
if (($artifactRootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
    throw "Audit packet root must not be a link or reparse point: $artifactRoot"
}

$relativePacketPath = [System.IO.Path]::GetRelativePath($artifactRoot, $fullPacketPath)
$segments = @($relativePacketPath -split '[\\/]')
$currentPath = $artifactRoot
for ($index = 0; $index -lt ($segments.Count - 1); $index++) {
    $currentPath = Join-Path -Path $currentPath -ChildPath $segments[$index]
    $directoryItem = Get-Item -LiteralPath $currentPath -Force -ErrorAction Stop
    if (-not $directoryItem.PSIsContainer -or ($directoryItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Audit packet traverses a link, reparse point, or non-directory ancestor: $currentPath"
    }
}

$packetItem = Get-Item -LiteralPath $fullPacketPath -Force -ErrorAction Stop
if ($packetItem.PSIsContainer -or ($packetItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
    throw "Audit packet must be a regular non-link file: $fullPacketPath"
}

$stream = [System.IO.File]::Open($fullPacketPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
try {
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = [Convert]::ToHexString($sha256.ComputeHash($stream)).ToLowerInvariant()
    }
    finally {
        $sha256.Dispose()
    }

    $content = $null
    if ($IncludeContent) {
        $stream.Position = 0
        $reader = [System.IO.StreamReader]::new($stream, [System.Text.Encoding]::UTF8, $true, 4096, $true)
        try {
            $content = $reader.ReadToEnd()
        }
        finally {
            $reader.Dispose()
        }
    }
}
finally {
    $stream.Dispose()
}

[pscustomobject]@{
    path = $fullPacketPath
    sha256 = $hash
    content = $content
}
