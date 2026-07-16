[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$RawReviewPath,

    [Parameter(Mandatory = $true)]
    [string]$AuditMode,

    [Parameter(Mandatory = $true)]
    [string]$ProjectPath,

    [Parameter(Mandatory = $true)]
    [string]$Scope,

    [string[]]$Reference = @(),

    [ValidateSet("auto", "accept", "fix-and-rerun", "escalate-to-human", "archive-only")]
    [string]$Disposition = "auto",

    [string]$NextAction = "",

    [string]$ExpectedReviewersPath,

    [string]$ExpectedPacketPath,

    [string]$OutputPath,

    [switch]$ForceOverwrite
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$allowedSeverities = @("Critical", "Warning", "Suggestion")
$allowedVerdicts = @("accept", "fix-and-rerun", "escalate-to-human", "archive-only")
$allowedStatuses = @("completed", "timeout", "invalid", "failed")
$allowedReferenceKinds = @("local-project", "local-skill", "official-doc", "external-repo", "article", "public-url", "other")

function Test-Property {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Object,

        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    return ($Object.PSObject.Properties.Name -contains $Name)
}

function Get-PropertyValue {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Object,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [object]$Default = $null
    )

    if (Test-Property -Object $Object -Name $Name) {
        return $Object.$Name
    }

    return $Default
}

function Convert-ToArray {
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return @()
    }

    return @($Value)
}

function Convert-ReferenceEntry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Entry
    )

    $parts = $Entry.Split("|", 3)
    if ($parts.Count -lt 3) {
        return "- unclassified: $(ConvertTo-MarkdownInline -Value $Entry)"
    }

    $kind = ConvertTo-MarkdownInline -Value $parts[0].Trim()
    $target = ConvertTo-MarkdownInline -Value $parts[1].Trim()
    $reason = ConvertTo-MarkdownInline -Value $parts[2].Trim()
    return "- ${kind}: ${target} - $reason"
}

function Convert-ReferenceInput {
    param(
        [Parameter(Mandatory = $true)]
        [object]$ReferenceInput
    )

    if ($ReferenceInput -is [string]) {
        return "- $(ConvertTo-MarkdownInline -Value $ReferenceInput)"
    }

    $kind = [string](Get-PropertyValue -Object $ReferenceInput -Name "kind" -Default "unclassified")
    $target = [string](Get-PropertyValue -Object $ReferenceInput -Name "target" -Default "")
    $reason = [string](Get-PropertyValue -Object $ReferenceInput -Name "reason" -Default "")
    return "- $(ConvertTo-MarkdownInline -Value $kind): $(ConvertTo-MarkdownInline -Value $target) - $(ConvertTo-MarkdownInline -Value $reason)"
}

function Get-SectionContent {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text,

        [Parameter(Mandatory = $true)]
        [string[]]$SectionNames
    )

    $joinedNames = ($SectionNames | ForEach-Object { [regex]::Escape($_) }) -join "|"
    $boundaryNames = "Critical|Warning|Warnings|Suggestion|Suggestions|Assumptions|Reference Inputs Used"
    $pattern = "(?ms)^[#\-\*\s]*?(?:$joinedNames)\s*:?\s*$\r?\n(.*?)(?=^[#\-\*\s]*?(?:$boundaryNames)\s*:?\s*$|\z)"
    $match = [regex]::Match($Text, $pattern)
    if ($match.Success) {
        $value = $match.Groups[1].Value.Trim()
        if (-not [string]::IsNullOrWhiteSpace($value)) {
            return $value
        }
    }

    return "- none"
}

function Convert-LegacyReferenceBlock {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Block
    )

    $references = @()
    foreach ($line in ($Block -split "`r?`n")) {
        if ([string]::IsNullOrWhiteSpace($line)) {
            continue
        }
        if ($line -notmatch '^\s*-\s*([a-z-]+)\s*:\s*(.+?)\s+-\s+(.+?)\s*$') {
            throw "legacy reference entry must use '- kind: target - reason': $line"
        }

        $kind = $Matches[1]
        $target = $Matches[2].Trim()
        $reason = $Matches[3].Trim()
        if ($allowedReferenceKinds -notcontains $kind -or [string]::IsNullOrWhiteSpace($target) -or [string]::IsNullOrWhiteSpace($reason)) {
            throw "legacy reference entry is not canonical: $line"
        }
        $references += [pscustomobject]@{ kind = $kind; target = $target; reason = $reason }
    }

    return @($references)
}

function Test-ReviewerResult {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Result
    )

    $required = @(
        "reviewer_id",
        "verdict",
        "findings",
        "assumptions",
        "reference_inputs_used",
        "confidence",
        "requires_rerun"
    )

    $actualProperties = @($Result.PSObject.Properties | ForEach-Object { $_.Name })
    $missing = @($required | Where-Object { $actualProperties -notcontains $_ })
    if ($missing.Count -gt 0) {
        return "missing required field(s): $($missing -join ', ')"
    }

    $unexpected = @($actualProperties | Where-Object { $required -notcontains $_ })
    if ($unexpected.Count -gt 0) {
        return "unexpected field(s): $($unexpected -join ', ')"
    }

    if (-not ($Result.reviewer_id -is [string]) -or [string]::IsNullOrWhiteSpace([string]$Result.reviewer_id)) {
        return "reviewer_id must be a non-empty string"
    }

    if (-not ($Result.verdict -is [string])) {
        return "verdict must be a string"
    }

    $verdict = [string]$Result.verdict
    if ($allowedVerdicts -notcontains $verdict) {
        return "invalid verdict: $verdict"
    }

    $confidence = $Result.confidence
    $numericTypes = @([byte], [sbyte], [short], [ushort], [int], [uint], [long], [ulong], [float], [double], [decimal])
    if (@($numericTypes | Where-Object { $confidence -is $_ }).Count -eq 0) {
        return "confidence must be numeric"
    }

    if ([double]$confidence -lt 0 -or [double]$confidence -gt 1) {
        return "confidence must be between 0 and 1"
    }

    $requiresRerun = $Result.requires_rerun
    if (-not ($requiresRerun -is [bool])) {
        return "requires_rerun must be boolean"
    }

    if (-not ($Result.findings -is [System.Array])) {
        return "findings must be an array"
    }

    $findingFields = @("severity", "title", "location", "risk", "recommended_action")
    foreach ($finding in $Result.findings) {
        if ($null -eq $finding) {
            return "finding must be an object"
        }

        $findingProperties = @($finding.PSObject.Properties | ForEach-Object { $_.Name })
        $missingFindingFields = @($findingFields | Where-Object { $findingProperties -notcontains $_ })
        if ($missingFindingFields.Count -gt 0) {
            return "finding missing required field(s): $($missingFindingFields -join ', ')"
        }

        $unexpectedFindingFields = @($findingProperties | Where-Object { $findingFields -notcontains $_ })
        if ($unexpectedFindingFields.Count -gt 0) {
            return "finding has unexpected field(s): $($unexpectedFindingFields -join ', ')"
        }

        foreach ($field in $findingFields) {
            if (-not ($finding.$field -is [string]) -or [string]::IsNullOrWhiteSpace([string]$finding.$field)) {
                return "finding field must be a non-empty string: $field"
            }
        }

        $severity = [string]$finding.severity
        if ($allowedSeverities -notcontains $severity) {
            return "invalid finding severity: $severity"
        }
    }

    if (-not ($Result.assumptions -is [System.Array])) {
        return "assumptions must be an array"
    }

    foreach ($assumption in $Result.assumptions) {
        if (-not ($assumption -is [string])) {
            return "assumptions must contain only strings"
        }
    }

    if (-not ($Result.reference_inputs_used -is [System.Array])) {
        return "reference_inputs_used must be an array"
    }

    $referenceFields = @("kind", "target", "reason")
    foreach ($referenceInput in $Result.reference_inputs_used) {
        if ($null -eq $referenceInput) {
            return "reference input must be an object"
        }

        $referenceProperties = @($referenceInput.PSObject.Properties | ForEach-Object { $_.Name })
        $missingReferenceFields = @($referenceFields | Where-Object { $referenceProperties -notcontains $_ })
        if ($missingReferenceFields.Count -gt 0) {
            return "reference input missing required field(s): $($missingReferenceFields -join ', ')"
        }

        $unexpectedReferenceFields = @($referenceProperties | Where-Object { $referenceFields -notcontains $_ })
        if ($unexpectedReferenceFields.Count -gt 0) {
            return "reference input has unexpected field(s): $($unexpectedReferenceFields -join ', ')"
        }

        foreach ($field in $referenceFields) {
            if (-not ($referenceInput.$field -is [string]) -or [string]::IsNullOrWhiteSpace([string]$referenceInput.$field)) {
                return "reference input field must be a non-empty string: $field"
            }
        }

        if ($allowedReferenceKinds -notcontains [string]$referenceInput.kind) {
            return "invalid reference input kind: $($referenceInput.kind)"
        }
    }

    return $null
}

function New-InvalidWrapper {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ReviewerId,

        [Parameter(Mandatory = $true)]
        [string]$ErrorMessage,

        [string]$RawResultPath = ""
    )

    return [pscustomobject]@{
        reviewer_id = $ReviewerId
        status = "invalid"
        result = $null
        error = $ErrorMessage
        timed_out = $false
        raw_result_path = $RawResultPath
        validated_at = (Get-Date).ToUniversalTime().ToString("o")
    }
}

function Convert-ToResultWrapper {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Item,

        [string]$RawResultPath = ""
    )

    if ((Test-Property -Object $Item -Name "status") -and (Test-Property -Object $Item -Name "result")) {
        $wrapperRequiredFields = @("reviewer_id", "status", "result")
        $wrapperAllowedFields = @("reviewer_id", "status", "result", "error", "timed_out", "raw_result_path", "validated_at", "packet_path", "packet_sha256", "request_id", "correlation_id")
        $wrapperProperties = @($Item.PSObject.Properties | ForEach-Object { $_.Name })
        $missingWrapperFields = @($wrapperRequiredFields | Where-Object { $wrapperProperties -notcontains $_ })
        if ($missingWrapperFields.Count -gt 0) {
            return New-InvalidWrapper -ReviewerId "unknown-reviewer" -ErrorMessage "wrapper missing required field(s): $($missingWrapperFields -join ', ')" -RawResultPath $RawResultPath
        }

        $unexpectedWrapperFields = @($wrapperProperties | Where-Object { $wrapperAllowedFields -notcontains $_ })
        if ($unexpectedWrapperFields.Count -gt 0) {
            return New-InvalidWrapper -ReviewerId ([string]$Item.reviewer_id) -ErrorMessage "wrapper has unexpected field(s): $($unexpectedWrapperFields -join ', ')" -RawResultPath $RawResultPath
        }

        $status = [string](Get-PropertyValue -Object $Item -Name "status")
        $reviewerId = [string](Get-PropertyValue -Object $Item -Name "reviewer_id" -Default "unknown-reviewer")
        if ([string]::IsNullOrWhiteSpace($reviewerId)) {
            return New-InvalidWrapper -ReviewerId "unknown-reviewer" -ErrorMessage "wrapper reviewer_id must be a non-empty string" -RawResultPath $RawResultPath
        }

        if ($allowedStatuses -notcontains $status) {
            return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage "invalid wrapper status: $status" -RawResultPath $RawResultPath
        }

        $result = Get-PropertyValue -Object $Item -Name "result"
        if ($status -eq "completed") {
            if ($null -eq $result) {
                return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage "completed wrapper has null result" -RawResultPath $RawResultPath
            }

            $validationError = Test-ReviewerResult -Result $result
            if ($validationError) {
                return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage $validationError -RawResultPath $RawResultPath
            }

            if ([string]$result.reviewer_id -ne $reviewerId) {
                return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage "wrapper reviewer_id does not match result reviewer_id" -RawResultPath $RawResultPath
            }
        }

        if ((Test-Property -Object $Item -Name "timed_out") -and -not ($Item.timed_out -is [bool])) {
            return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage "wrapper timed_out must be boolean" -RawResultPath $RawResultPath
        }

        $timedOut = [bool](Get-PropertyValue -Object $Item -Name "timed_out" -Default ($status -eq "timeout"))
        $wrapperError = Get-PropertyValue -Object $Item -Name "error" -Default $null
        if ($status -eq "completed" -and ($timedOut -or $null -ne $wrapperError)) {
            return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage "completed wrapper requires timed_out=false and error=null" -RawResultPath $RawResultPath
        }
        if ($status -eq "timeout" -and (-not $timedOut -or $null -ne $result)) {
            return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage "timeout wrapper requires timed_out=true and result=null" -RawResultPath $RawResultPath
        }
        if ($status -in @("failed", "invalid") -and ($timedOut -or $null -ne $result)) {
            return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage "$status wrapper requires timed_out=false and result=null" -RawResultPath $RawResultPath
        }

        $provenanceFields = @("packet_path", "packet_sha256", "request_id", "correlation_id")
        $presentProvenanceFields = @($provenanceFields | Where-Object { Test-Property -Object $Item -Name $_ })
        if ($presentProvenanceFields.Count -ne 0 -and $presentProvenanceFields.Count -ne $provenanceFields.Count) {
            return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage "wrapper provenance must contain packet_path, packet_sha256, request_id, and correlation_id together" -RawResultPath $RawResultPath
        }
        if ($presentProvenanceFields.Count -eq $provenanceFields.Count) {
            foreach ($field in $provenanceFields) {
                if (-not ($Item.$field -is [string]) -or [string]::IsNullOrWhiteSpace([string]$Item.$field)) {
                    return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage "wrapper provenance field must be a non-empty string: $field" -RawResultPath $RawResultPath
                }
            }
            if ([string]$Item.packet_sha256 -notmatch '^[a-fA-F0-9]{64}$') {
                return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage "wrapper packet provenance hash is invalid" -RawResultPath $RawResultPath
            }
        }

        return [pscustomobject]@{
            reviewer_id = $reviewerId
            status = $status
            result = $result
            error = $wrapperError
            timed_out = $timedOut
            raw_result_path = [string](Get-PropertyValue -Object $Item -Name "raw_result_path" -Default $RawResultPath)
            validated_at = [string](Get-PropertyValue -Object $Item -Name "validated_at" -Default (Get-Date).ToUniversalTime().ToString("o"))
            packet_path = Get-PropertyValue -Object $Item -Name "packet_path" -Default $null
            packet_sha256 = Get-PropertyValue -Object $Item -Name "packet_sha256" -Default $null
            request_id = Get-PropertyValue -Object $Item -Name "request_id" -Default $null
            correlation_id = Get-PropertyValue -Object $Item -Name "correlation_id" -Default $null
        }
    }

    $reviewerId = [string](Get-PropertyValue -Object $Item -Name "reviewer_id" -Default "unknown-reviewer")
    $validationError = Test-ReviewerResult -Result $Item
    if ($validationError) {
        return New-InvalidWrapper -ReviewerId $reviewerId -ErrorMessage $validationError -RawResultPath $RawResultPath
    }

    return [pscustomobject]@{
        reviewer_id = $reviewerId
        status = "completed"
        result = $Item
        error = $null
        timed_out = $false
        raw_result_path = $RawResultPath
        validated_at = (Get-Date).ToUniversalTime().ToString("o")
        packet_path = $null
        packet_sha256 = $null
        request_id = $null
        correlation_id = $null
    }
}

function Read-JsonWrappersFromFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $rawText = Get-Content -LiteralPath $Path -Raw
    try {
        $json = $rawText | ConvertFrom-Json -NoEnumerate
    }
    catch {
        return @((New-InvalidWrapper -ReviewerId (Split-Path -Path $Path -LeafBase) -ErrorMessage "invalid JSON: $($_.Exception.Message)" -RawResultPath $Path))
    }

    if ($null -eq $json) {
        return @((New-InvalidWrapper -ReviewerId (Split-Path -Path $Path -LeafBase) -ErrorMessage "JSON result is null" -RawResultPath $Path))
    }

    $items = @($json)
    if ($items.Count -eq 0) {
        return @((New-InvalidWrapper -ReviewerId (Split-Path -Path $Path -LeafBase) -ErrorMessage "JSON result array is empty" -RawResultPath $Path))
    }

    return @($items | ForEach-Object { Convert-ToResultWrapper -Item $_ -RawResultPath $Path })
}

function Read-ReviewWrappers {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $item = Get-Item -LiteralPath $Path
    if ($item.PSIsContainer) {
        $files = @(Get-ChildItem -LiteralPath $item.FullName -Filter "*.result.json" -File | Sort-Object Name)
        if ($files.Count -eq 0) {
            return @((New-InvalidWrapper -ReviewerId "results-directory" -ErrorMessage "no *.result.json files found" -RawResultPath $item.FullName))
        }

        return @($files | ForEach-Object { Read-JsonWrappersFromFile -Path $_.FullName })
    }

    if ($item.Extension -ieq ".json") {
        return Read-JsonWrappersFromFile -Path $item.FullName
    }

    $rawText = Get-Content -LiteralPath $item.FullName -Raw
    $legacyResult = [pscustomobject]@{
        reviewer_id = "legacy-markdown"
        verdict = "fix-and-rerun"
        findings = @()
        assumptions = @()
        reference_inputs_used = @()
        confidence = 0.5
        requires_rerun = $true
    }

    foreach ($severity in $allowedSeverities) {
        $sectionNames = if ($severity -eq "Warning") { @("Warning", "Warnings") } elseif ($severity -eq "Suggestion") { @("Suggestion", "Suggestions") } else { @("Critical") }
        $block = Get-SectionContent -Text $rawText -SectionNames $sectionNames
        if ($block -ne "- none") {
            $legacyResult.findings += [pscustomobject]@{
                severity = $severity
                title = "Legacy Markdown $severity finding"
                location = "raw review"
                risk = $block
                recommended_action = "Inspect the legacy Markdown reviewer output."
            }
        }
    }

    $assumptionBlock = Get-SectionContent -Text $rawText -SectionNames @("Assumptions")
    if ($assumptionBlock -ne "- none") {
        $legacyResult.assumptions = @($assumptionBlock)
    }

    $referenceBlock = Get-SectionContent -Text $rawText -SectionNames @("Reference Inputs Used")
    if ($referenceBlock -ne "- none") {
        try {
            $legacyResult.reference_inputs_used = @(Convert-LegacyReferenceBlock -Block $referenceBlock)
        }
        catch {
            return @((New-InvalidWrapper -ReviewerId "legacy-markdown" -ErrorMessage $_.Exception.Message -RawResultPath $item.FullName))
        }
    }

    return @((Convert-ToResultWrapper -Item $legacyResult -RawResultPath $item.FullName))
}

function Get-ExpectedReviewerSet {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RawPath,

        [string]$ManifestPath,

        [string]$AuditMode
        ,
        [Parameter(Mandatory = $true)]
        [string]$ProjectPath
    )

    $candidatePath = $null
    if (-not [string]::IsNullOrWhiteSpace($ManifestPath)) {
        $candidatePath = $ManifestPath
    }
    else {
        $rawItem = Get-Item -LiteralPath $RawPath
        $rawDirectory = if ($rawItem.PSIsContainer) { $rawItem.FullName } else { $rawItem.DirectoryName }
        $candidates = @()
        if ($rawItem.PSIsContainer) {
            $candidates += Join-Path -Path (Split-Path -Path $rawDirectory -Parent) -ChildPath "requests\manifest.json"
        }
        elseif ($AuditMode -eq "tb2-template") {
            $candidates += Join-Path -Path (Split-Path -Path $rawDirectory -Parent) -ChildPath "requests\manifest.json"
        }
        $candidatePath = @($candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1)
        if ($candidatePath.Count -gt 0) {
            $candidatePath = [string]$candidatePath[0]
        }
        else {
            $candidatePath = $null
        }
    }

    if ([string]::IsNullOrWhiteSpace([string]$candidatePath)) {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $null; error = $null }
    }

    if ([string]$candidatePath -match '^(?:\\\\|//)' -or [Uri]::IsWellFormedUriString([string]$candidatePath, [UriKind]::Absolute)) {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $candidatePath; error = "expected reviewer manifest must be a local project path" }
    }

    $resolvedProjectPath = (Resolve-Path -LiteralPath $ProjectPath).Path
    $auditRoot = [System.IO.Path]::GetFullPath((Join-Path -Path $resolvedProjectPath -ChildPath ".audit"))
    $resolvedManifestPath = [System.IO.Path]::GetFullPath([string]$candidatePath)
    $relativeManifestPath = [System.IO.Path]::GetRelativePath($auditRoot, $resolvedManifestPath).Replace("\", "/")
    if ($relativeManifestPath -notmatch '^tb2/runs/([^/]+)/requests/manifest\.json$') {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest must be the exported request manifest under .audit/tb2/runs/<correlation-id>/requests" }
    }
    $pathCorrelationId = $Matches[1]
    try {
        $currentManifestPath = $auditRoot
        foreach ($segment in @($relativeManifestPath -split '/')) {
            $currentManifestPath = Join-Path -Path $currentManifestPath -ChildPath $segment
            $manifestItem = Get-Item -LiteralPath $currentManifestPath -Force -ErrorAction Stop
            if (($manifestItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                throw "manifest path contains a link or reparse point"
            }
        }
        if ($manifestItem.PSIsContainer) {
            throw "manifest path is not a regular file"
        }
    }
    catch {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest is unavailable or unsafe: $($_.Exception.Message)" }
    }
    try {
        $manifest = Get-Content -LiteralPath $resolvedManifestPath -Raw | ConvertFrom-Json
    }
    catch {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "invalid expected reviewer manifest JSON: $($_.Exception.Message)" }
    }

    $manifestRequiredFields = @("schema_version", "correlation_id", "workstream_id", "audit_mode", "target_project", "packet_path", "packet_sha256", "packet_transport", "timeout_seconds", "requests", "results_directory", "note")
    $manifestProperties = @($manifest.PSObject.Properties | ForEach-Object { $_.Name })
    $missingManifestFields = @($manifestRequiredFields | Where-Object { $manifestProperties -notcontains $_ })
    if ($missingManifestFields.Count -gt 0) {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest missing required field(s): $($missingManifestFields -join ', ')" }
    }
    $unexpectedManifestFields = @($manifestProperties | Where-Object { $manifestRequiredFields -notcontains $_ })
    if ($unexpectedManifestFields.Count -gt 0) {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest has unexpected field(s): $($unexpectedManifestFields -join ', ')" }
    }
    if (-not ($manifest.schema_version -is [string]) -or [string]$manifest.schema_version -cne "external-audit-orchestrator.tb2.request-manifest.v1") {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest has unsupported schema_version" }
    }
    if ([string]$manifest.target_project -ne $resolvedProjectPath -or [string]$manifest.audit_mode -cne "tb2-template-export" -or
        [string]$manifest.correlation_id -ne $pathCorrelationId) {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest project, mode, or path correlation does not match the trusted run" }
    }

    try {
        $trustedManifestPacket = & (Join-Path -Path $PSScriptRoot -ChildPath "get-trusted-audit-packet.ps1") -ProjectPath $resolvedProjectPath -PacketPath ([string]$manifest.packet_path)
    }
    catch {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest packet is unavailable or unsafe: $($_.Exception.Message)" }
    }
    if ([string]$manifest.packet_sha256 -ne [string]$trustedManifestPacket.sha256) {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest packet hash does not match the trusted packet" }
    }

    if (-not (Test-Property -Object $manifest -Name "requests") -or -not ($manifest.requests -is [System.Array])) {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest requests must be an array" }
    }

    $ids = @()
    $requestIds = @{}
    foreach ($request in $manifest.requests) {
        if ($null -eq $request) {
            return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest contains an invalid request record" }
        }
        $requestProperties = @($request.PSObject.Properties | ForEach-Object { $_.Name })
        $requestFields = @("reviewer_id", "role", "request_id", "request_path")
        if (@($requestFields | Where-Object { $requestProperties -notcontains $_ }).Count -gt 0 -or
            @($requestProperties | Where-Object { $requestFields -notcontains $_ }).Count -gt 0) {
            return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest contains an invalid request record shape" }
        }
        if (-not (Test-Property -Object $request -Name "reviewer_id") -or
            -not ($request.reviewer_id -is [string]) -or [string]::IsNullOrWhiteSpace([string]$request.reviewer_id)) {
            return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest contains an invalid reviewer_id" }
        }
        $resolvedRequestPath = [System.IO.Path]::GetFullPath([string]$request.request_path)
        if ((Split-Path -Path $resolvedRequestPath -Parent) -ne (Split-Path -Path $resolvedManifestPath -Parent)) {
            return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest request_path escapes the trusted request directory" }
        }
        $ids += [string]$request.reviewer_id
        if (-not (Test-Property -Object $request -Name "request_id") -or -not ($request.request_id -is [string]) -or [string]::IsNullOrWhiteSpace([string]$request.request_id)) {
            return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest contains an invalid request_id" }
        }
        $requestIds[[string]$request.reviewer_id] = [string]$request.request_id
    }

    if ($ids.Count -eq 0) {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest contains no reviewers" }
    }

    $duplicateIds = @($ids | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    if ($duplicateIds.Count -gt 0) {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest contains duplicate reviewer_id values: $($duplicateIds -join ', ')" }
    }

    if (-not (Test-Property -Object $manifest -Name "packet_sha256") -or [string]$manifest.packet_sha256 -notmatch '^[a-fA-F0-9]{64}$' -or
        -not (Test-Property -Object $manifest -Name "correlation_id") -or [string]::IsNullOrWhiteSpace([string]$manifest.correlation_id)) {
        return [pscustomobject]@{ reviewer_ids = @(); manifest_path = $resolvedManifestPath; error = "expected reviewer manifest has invalid packet or correlation provenance" }
    }

    return [pscustomobject]@{
        reviewer_ids = @($ids)
        request_ids = $requestIds
        packet_sha256 = ([string]$manifest.packet_sha256).ToLowerInvariant()
        packet_path = [string]$manifest.packet_path
        correlation_id = [string]$manifest.correlation_id
        manifest_path = $resolvedManifestPath
        error = $null
    }
}

function Complete-ReviewerSet {
    param(
        [AllowEmptyCollection()]
        [object[]]$Wrappers,

        [Parameter(Mandatory = $true)]
        [object]$ExpectedReviewerSet,

        [Parameter(Mandatory = $true)]
        [string]$RawPath
    )

    $completedSet = @($Wrappers)
    if ($completedSet.Count -eq 0) {
        $completedSet += New-InvalidWrapper -ReviewerId "reviewer-set" -ErrorMessage "reviewer result set is empty" -RawResultPath $RawPath
    }

    $duplicateIds = @($completedSet | Group-Object reviewer_id | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    if ($duplicateIds.Count -gt 0) {
        $completedSet = @($completedSet | Where-Object { $duplicateIds -notcontains $_.reviewer_id })
        foreach ($duplicateId in $duplicateIds) {
            $completedSet += New-InvalidWrapper -ReviewerId $duplicateId -ErrorMessage "duplicate reviewer result: $duplicateId" -RawResultPath $RawPath
        }
    }

    if (-not [string]::IsNullOrWhiteSpace([string]$ExpectedReviewerSet.error)) {
        $completedSet += New-InvalidWrapper -ReviewerId "reviewer-manifest" -ErrorMessage ([string]$ExpectedReviewerSet.error) -RawResultPath ([string]$ExpectedReviewerSet.manifest_path)
        return @($completedSet)
    }

    $expectedIds = @($ExpectedReviewerSet.reviewer_ids)
    if ($expectedIds.Count -eq 0) {
        return @($completedSet)
    }

    $actualIds = @($completedSet | ForEach-Object { [string]$_.reviewer_id })
    foreach ($missingId in @($expectedIds | Where-Object { $actualIds -notcontains $_ })) {
        $completedSet += New-InvalidWrapper -ReviewerId $missingId -ErrorMessage "missing expected reviewer result: $missingId" -RawResultPath ([string]$ExpectedReviewerSet.manifest_path)
    }

    foreach ($expectedId in @($expectedIds | Where-Object { $actualIds -contains $_ })) {
        $wrapper = @($completedSet | Where-Object { $_.reviewer_id -eq $expectedId } | Select-Object -First 1)[0]
        $expectedRequestId = $ExpectedReviewerSet.request_ids[$expectedId]
        if ([string]::IsNullOrWhiteSpace([string](Get-PropertyValue -Object $wrapper -Name "packet_sha256")) -or
            [string]$wrapper.packet_sha256 -ne [string]$ExpectedReviewerSet.packet_sha256 -or
            [string]$wrapper.packet_path -ne [string]$ExpectedReviewerSet.packet_path -or
            [string]$wrapper.request_id -ne [string]$expectedRequestId -or
            [string]$wrapper.correlation_id -ne [string]$ExpectedReviewerSet.correlation_id) {
            $completedSet += New-InvalidWrapper -ReviewerId "reviewer-provenance" -ErrorMessage "reviewer result provenance does not match manifest for $expectedId" -RawResultPath ([string]$ExpectedReviewerSet.manifest_path)
        }
    }

    $unexpectedIds = @($actualIds | Where-Object { $expectedIds -notcontains $_ })
    if ($unexpectedIds.Count -gt 0) {
        $completedSet += New-InvalidWrapper -ReviewerId "reviewer-set" -ErrorMessage "unexpected reviewer result(s): $($unexpectedIds -join ', ')" -RawResultPath $RawPath
    }

    return @($completedSet)
}

function Format-Findings {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Wrappers,

        [Parameter(Mandatory = $true)]
        [string]$Severity
    )

    $lines = @()
    foreach ($wrapper in $Wrappers) {
        if ($wrapper.status -ne "completed" -or $null -eq $wrapper.result) {
            continue
        }

        foreach ($finding in (Convert-ToArray -Value (Get-PropertyValue -Object $wrapper.result -Name "findings"))) {
            if ([string](Get-PropertyValue -Object $finding -Name "severity") -ne $Severity) {
                continue
            }

            $title = ConvertTo-MarkdownInline -Value (Get-PropertyValue -Object $finding -Name "title")
            $location = ConvertTo-MarkdownInline -Value (Get-PropertyValue -Object $finding -Name "location")
            $risk = ConvertTo-MarkdownInline -Value (Get-PropertyValue -Object $finding -Name "risk")
            $action = ConvertTo-MarkdownInline -Value (Get-PropertyValue -Object $finding -Name "recommended_action")
            $reviewerId = ConvertTo-MarkdownInline -Value $wrapper.reviewer_id
            $lines += "- [$reviewerId] $title"
            $lines += "  - location: $location"
            $lines += "  - risk: $risk"
            $lines += "  - recommended action: $action"
        }
    }

    if ($lines.Count -eq 0) {
        return "- none"
    }

    return ($lines -join [Environment]::NewLine)
}

function Get-ReviewerStatusBlock {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Wrappers
    )

    return (($Wrappers | ForEach-Object {
        $errorText = if ([string]::IsNullOrWhiteSpace([string]$_.error)) { "none" } else { [string]$_.error }
        "- $(ConvertTo-MarkdownInline -Value $_.reviewer_id): status=$(ConvertTo-MarkdownInline -Value $_.status); timed_out=$($_.timed_out); raw_result=$(ConvertTo-MarkdownInline -Value $_.raw_result_path); error=$(ConvertTo-MarkdownInline -Value $errorText)"
    }) -join [Environment]::NewLine)
}

function Get-AssumptionBlock {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Wrappers
    )

    $lines = @()
    foreach ($wrapper in $Wrappers) {
        if ($wrapper.status -ne "completed" -or $null -eq $wrapper.result) {
            continue
        }

        foreach ($assumption in (Convert-ToArray -Value (Get-PropertyValue -Object $wrapper.result -Name "assumptions"))) {
            $lines += "- [$(ConvertTo-MarkdownInline -Value $wrapper.reviewer_id)] $(ConvertTo-MarkdownInline -Value $assumption)"
        }
    }

    if ($lines.Count -eq 0) {
        return "- none"
    }

    return ($lines -join [Environment]::NewLine)
}

function Get-ReferenceBlock {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Wrappers,

        [string[]]$ExplicitReferences
    )

    $lines = @()
    if ($ExplicitReferences.Count -gt 0) {
        $lines += ($ExplicitReferences | ForEach-Object { Convert-ReferenceEntry -Entry $_ })
    }

    foreach ($wrapper in $Wrappers) {
        if ($wrapper.status -ne "completed" -or $null -eq $wrapper.result) {
            continue
        }

        foreach ($referenceInput in (Convert-ToArray -Value (Get-PropertyValue -Object $wrapper.result -Name "reference_inputs_used"))) {
            $lines += Convert-ReferenceInput -ReferenceInput $referenceInput
        }
    }

    if ($lines.Count -eq 0) {
        return "- none"
    }

    return (($lines | Select-Object -Unique) -join [Environment]::NewLine)
}

function Resolve-Disposition {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Wrappers,

        [Parameter(Mandatory = $true)]
        [string]$RequestedDisposition
    )

    # archive-only never represents acceptance, so it is always a safe operator override.
    if ($RequestedDisposition -eq "archive-only") {
        return "archive-only"
    }

    if ($RequestedDisposition -eq "escalate-to-human") {
        return "escalate-to-human"
    }

    foreach ($wrapper in @($Wrappers | Where-Object { $_.status -eq "completed" -and $null -ne $_.result })) {
        if ([string](Get-PropertyValue -Object $wrapper.result -Name "verdict") -eq "escalate-to-human") {
            return "escalate-to-human"
        }
    }

    if (@($Wrappers | Where-Object { $_.status -ne "completed" }).Count -gt 0) {
        if ($RequestedDisposition -eq "escalate-to-human") {
            return "escalate-to-human"
        }

        return "fix-and-rerun"
    }

    $requiresFix = $false
    $requiresArchive = $false
    foreach ($wrapper in $Wrappers) {
        $result = $wrapper.result
        $reviewerVerdict = [string](Get-PropertyValue -Object $result -Name "verdict")
        if ($reviewerVerdict -eq "escalate-to-human") {
            return "escalate-to-human"
        }

        if ($reviewerVerdict -eq "fix-and-rerun") {
            $requiresFix = $true
        }

        if ($reviewerVerdict -eq "archive-only") {
            $requiresArchive = $true
        }

        if ([bool](Get-PropertyValue -Object $result -Name "requires_rerun")) {
            $requiresFix = $true
        }

        foreach ($finding in (Convert-ToArray -Value (Get-PropertyValue -Object $result -Name "findings"))) {
            $severity = [string](Get-PropertyValue -Object $finding -Name "severity")
            if ($severity -eq "Critical" -or $severity -eq "Warning") {
                $requiresFix = $true
            }
        }
    }

    if ($requiresFix) {
        if ($RequestedDisposition -eq "escalate-to-human") {
            return "escalate-to-human"
        }

        return "fix-and-rerun"
    }

    if ($requiresArchive) {
        return "archive-only"
    }

    if ($RequestedDisposition -eq "fix-and-rerun" -or $RequestedDisposition -eq "escalate-to-human") {
        return $RequestedDisposition
    }

    return "accept"
}

function Get-ReviewerProvenanceBlock {
    param([Parameter(Mandatory = $true)][object[]]$Wrappers)
    $lines = @($Wrappers | Where-Object { -not [string]::IsNullOrWhiteSpace([string](Get-PropertyValue -Object $_ -Name "packet_sha256")) } | ForEach-Object {
        "- $(ConvertTo-MarkdownInline -Value $_.reviewer_id): packet_sha256=$(ConvertTo-MarkdownInline -Value $_.packet_sha256); request_id=$(ConvertTo-MarkdownInline -Value $_.request_id); correlation_id=$(ConvertTo-MarkdownInline -Value $_.correlation_id); packet_path=$(ConvertTo-MarkdownInline -Value $_.packet_path)"
    })
    if ($lines.Count -eq 0) { return "- none supplied" }
    return $lines -join [Environment]::NewLine
}

function ConvertTo-MarkdownInline {
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return ""
    }

    $text = [string]$Value
    $text = $text -replace "`r?`n", " ⏎ "
    $text = $text.Replace('\', '\\')
    foreach ($character in @('`', '*', '_', '[', ']')) {
        $text = $text.Replace($character, ('\' + $character))
    }
    $text = $text.Replace("<", "&lt;").Replace(">", "&gt;")
    return $text
}

function Resolve-NextAction {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FinalDisposition,

        [string]$RequestedNextAction
    )

    if ($FinalDisposition -eq "accept" -and -not [string]::IsNullOrWhiteSpace($RequestedNextAction)) {
        return $RequestedNextAction
    }

    switch ($FinalDisposition) {
        "accept" { return "Archive the audit artifacts and proceed with acceptance." }
        "escalate-to-human" { return "Escalate the audit report to a human reviewer before accepting or rerunning." }
        "archive-only" { return "Archive the audit artifacts without taking implementation action." }
        default { return "Review the findings, apply required fixes, and rerun the audit if any warning or higher issue was accepted." }
    }
}

function Initialize-AuditArtifactRoot {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectPath,

        [string[]]$DestinationPath = @()
    )

    & (Join-Path -Path $PSScriptRoot -ChildPath "ensure-audit-artifact-isolation.ps1") -ProjectPath $ProjectPath -DestinationPath $DestinationPath
}

$resolvedRawReviewPath = (Resolve-Path -LiteralPath $RawReviewPath).Path
$resolvedProjectPath = (Resolve-Path -LiteralPath $ProjectPath).Path
$projectName = Split-Path -Path $resolvedProjectPath -Leaf
$wrappers = @(Read-ReviewWrappers -Path $resolvedRawReviewPath)
$expectedReviewerSet = Get-ExpectedReviewerSet -RawPath $resolvedRawReviewPath -ManifestPath $ExpectedReviewersPath -AuditMode $AuditMode -ProjectPath $resolvedProjectPath
$wrappers = @(Complete-ReviewerSet -Wrappers $wrappers -ExpectedReviewerSet $expectedReviewerSet -RawPath $resolvedRawReviewPath)

if ($AuditMode -eq "codex-exec") {
    if ([string]::IsNullOrWhiteSpace($ExpectedPacketPath)) {
        $wrappers += New-InvalidWrapper -ReviewerId "reviewer-provenance" -ErrorMessage "codex-exec requires an explicit trusted ExpectedPacketPath" -RawResultPath $resolvedRawReviewPath
    }
    else {
        try {
            $trustedPacket = & (Join-Path -Path $PSScriptRoot -ChildPath "get-trusted-audit-packet.ps1") -ProjectPath $resolvedProjectPath -PacketPath $ExpectedPacketPath
        }
        catch {
            $wrappers += New-InvalidWrapper -ReviewerId "reviewer-provenance" -ErrorMessage "ExpectedPacketPath must be a trusted regular packet: $($_.Exception.Message)" -RawResultPath $resolvedRawReviewPath
            $trustedPacket = $null
        }
        if ($null -ne $trustedPacket) {
            foreach ($wrapper in @($wrappers | Where-Object { $_.status -eq "completed" })) {
                if ([string]::IsNullOrWhiteSpace([string](Get-PropertyValue -Object $wrapper -Name "packet_sha256")) -or
                    -not ([string]$wrapper.packet_path).Equals([string]$trustedPacket.path, [StringComparison]::OrdinalIgnoreCase) -or
                    ([string]$wrapper.packet_sha256).ToLowerInvariant() -ne [string]$trustedPacket.sha256) {
                    $wrappers += New-InvalidWrapper -ReviewerId "reviewer-provenance" -ErrorMessage "codex-exec reviewer provenance does not match the explicit trusted packet" -RawResultPath $resolvedRawReviewPath
                }
            }
        }
    }
}
if ($AuditMode -eq "tb2-template" -and [string]::IsNullOrWhiteSpace([string]$expectedReviewerSet.manifest_path)) {
    $wrappers += New-InvalidWrapper -ReviewerId "reviewer-manifest" -ErrorMessage "tb2-template requires a valid request manifest" -RawResultPath $resolvedRawReviewPath
}

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $slug = (Get-Date -Format "yyyyMMdd-HHmmss-fff") + "-" + [guid]::NewGuid().ToString("N").Substring(0, 8)
    $OutputPath = Join-Path -Path $resolvedProjectPath -ChildPath ".audit\reports\audit-report-$slug.md"
}

$resolvedOutputPath = [System.IO.Path]::GetFullPath($OutputPath)
& (Join-Path -Path $PSScriptRoot -ChildPath "ensure-safe-output-destination.ps1") -ProjectPath $resolvedProjectPath -DestinationPath $resolvedOutputPath -ForceOverwrite:$ForceOverwrite
$auditRootPrefix = [System.IO.Path]::GetFullPath((Join-Path -Path $resolvedProjectPath -ChildPath ".audit")) + [System.IO.Path]::DirectorySeparatorChar
if ($resolvedOutputPath.StartsWith($auditRootPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    Initialize-AuditArtifactRoot -ProjectPath $resolvedProjectPath -DestinationPath $resolvedOutputPath
}
$OutputPath = $resolvedOutputPath

$criticalBlock = Format-Findings -Wrappers $wrappers -Severity "Critical"
$warningBlock = Format-Findings -Wrappers $wrappers -Severity "Warning"
$suggestionBlock = Format-Findings -Wrappers $wrappers -Severity "Suggestion"
$reviewerStatusBlock = Get-ReviewerStatusBlock -Wrappers $wrappers
$reviewerProvenanceBlock = Get-ReviewerProvenanceBlock -Wrappers $wrappers
$referenceBlock = Get-ReferenceBlock -Wrappers $wrappers -ExplicitReferences $Reference
$assumptionBlock = Get-AssumptionBlock -Wrappers $wrappers
$finalDisposition = Resolve-Disposition -Wrappers $wrappers -RequestedDisposition $Disposition
$finalNextAction = Resolve-NextAction -FinalDisposition $finalDisposition -RequestedNextAction $NextAction

$reviewedAt = Get-Date -Format s
$reportText = @"
# Audit Report

## Audit Mode

$AuditMode

## Scope

- project: $projectName
- path: $resolvedProjectPath
- scope: $Scope
- reviewed_at: $reviewedAt
- raw_review: $resolvedRawReviewPath

## Reviewer Status

$reviewerStatusBlock

## Reviewer Provenance

$reviewerProvenanceBlock

## Reference Inputs

$referenceBlock

## Findings

### Critical

$criticalBlock

### Warning

$warningBlock

### Suggestion

$suggestionBlock

## Assumptions

$assumptionBlock

## Disposition

$finalDisposition

## Next Action

$finalNextAction
"@

$outputDirectory = Split-Path -Path $OutputPath -Parent
if (-not [string]::IsNullOrWhiteSpace($outputDirectory)) {
    New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null
}
[System.IO.File]::WriteAllText($OutputPath, $reportText, [System.Text.Encoding]::UTF8)
Write-Output $OutputPath
