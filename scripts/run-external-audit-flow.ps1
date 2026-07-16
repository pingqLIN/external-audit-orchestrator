[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SkillRoot,

    [Parameter(Mandatory = $true)]
    [string]$TargetProject,

    [ValidateSet("same-provider-subagent", "external-web", "external-cli-mcp", "codex-exec", "tb2-template")]
    [string]$Mode = "same-provider-subagent",

    [ValidateSet("claude", "codex")]
    [string]$SameProvider = "claude",

    [string]$AuditId,

    [switch]$AllowDisabledAuditPath,

    [ValidateSet("WorkingTree", "Staged", "CommitRange", "Path", "Manual")]
    [string]$ScopeType = "WorkingTree",

    [string]$ScopeValue,

    [string]$Summary = "",

    [string[]]$Question = @(),

    [string[]]$Check = @(),

    [string[]]$Reference = @(),

    [string]$PacketPath,

    [string]$RawReviewPath,

    [string]$ExpectedReviewersPath,

    [ValidateSet("", "Y", "N", "O")]
    [string]$StartupGateAnswer = "",

    [string]$ReportPath,

    [ValidateSet("auto", "accept", "fix-and-rerun", "escalate-to-human", "archive-only")]
    [string]$Disposition = "auto",

    [string]$NextAction = "",

    [switch]$Apply,

    [switch]$ForceOverwriteReviewer
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$resolvedSkillRoot = (Resolve-Path -LiteralPath $SkillRoot).Path
$resolvedTargetProject = (Resolve-Path -LiteralPath $TargetProject).Path

$buildScript = Join-Path -Path $resolvedSkillRoot -ChildPath "scripts\build-audit-packet.ps1"
$normalizeScript = Join-Path -Path $resolvedSkillRoot -ChildPath "scripts\normalize-audit-report.ps1"
$claudeExportScript = Join-Path -Path $resolvedSkillRoot -ChildPath "scripts\export-claude-reviewer-bundle.ps1"
$codexExecExportScript = Join-Path -Path $resolvedSkillRoot -ChildPath "scripts\export-codex-exec-request.ps1"
$tb2ExportScript = Join-Path -Path $resolvedSkillRoot -ChildPath "scripts\export-tb2-audit-request.ps1"
$catalogScript = Join-Path -Path $resolvedSkillRoot -ChildPath "scripts\get-audit-catalog.ps1"

foreach ($requiredScript in @($buildScript, $normalizeScript, $claudeExportScript, $codexExecExportScript, $tb2ExportScript, $catalogScript)) {
    if (-not (Test-Path -LiteralPath $requiredScript)) {
        throw "Missing required script: $requiredScript"
    }
}

if (-not [string]::IsNullOrWhiteSpace($RawReviewPath)) {
    $resolvedRawReviewPath = (Resolve-Path -LiteralPath $RawReviewPath).Path
    $scopeLabel = switch ($ScopeType) {
        "CommitRange" { "commit-range: $ScopeValue" }
        "Path" { "path: $ScopeValue" }
        "Manual" { if ([string]::IsNullOrWhiteSpace($ScopeValue)) { "manual-question" } else { "manual-question: $ScopeValue" } }
        "Staged" { "staged" }
        default { "working-tree" }
    }
    $normalizeSplat = @{ RawReviewPath = $resolvedRawReviewPath; AuditMode = $Mode; ProjectPath = $resolvedTargetProject; Scope = $scopeLabel; Reference = $Reference; Disposition = $Disposition; NextAction = $NextAction }
    if (-not [string]::IsNullOrWhiteSpace($PacketPath)) { $normalizeSplat["ExpectedPacketPath"] = $PacketPath }
    if (-not [string]::IsNullOrWhiteSpace($ReportPath)) { $normalizeSplat["OutputPath"] = $ReportPath }
    if (-not [string]::IsNullOrWhiteSpace($ExpectedReviewersPath)) { $normalizeSplat["ExpectedReviewersPath"] = $ExpectedReviewersPath }
    $reportOutput = & $normalizeScript @normalizeSplat
    Write-Output (@("External audit normalization summary", "- mode: $Mode", "- target_project: $resolvedTargetProject", "- route_policy: not consulted for read-only evidence processing", "- raw_review: $resolvedRawReviewPath", "- packet_build: skipped; result provenance identifies the original packet", "- normalized_report: $reportOutput") -join [Environment]::NewLine)
    return
}

$routeIds = @(switch ($Mode) {
    "same-provider-subagent" {
        if ($SameProvider -eq "claude") { @("same-provider-claude") } else { @("same-provider-codex") }
    }
    "codex-exec" { @("codex-exec-openai") }
    "external-web" { @("external-web-chatgpt", "external-web-claude", "external-web-gemini") }
    "external-cli-mcp" { @("external-cli-mcp-generic") }
    "tb2-template" { @("tb2-template") }
})

if ($Mode -eq "external-web" -and [string]::IsNullOrWhiteSpace($AuditId)) {
    throw "External web mode requires -AuditId to select the exact provider route."
}

if (-not [string]::IsNullOrWhiteSpace($AuditId)) {
    if ($routeIds -notcontains $AuditId) {
        throw "Audit id '$AuditId' does not match mode '$Mode' and provider selection."
    }
    $routeIds = @($AuditId)
}

$statePath = Join-Path -Path $resolvedTargetProject -ChildPath ".audit\config\audit-paths.json"
$catalogSplat = @{}
if (Test-Path -LiteralPath $statePath) {
    $catalogSplat["StatePath"] = $statePath
}
$routeRows = @(& $catalogScript @catalogSplat | Where-Object { $routeIds -contains $_.id })
if ($routeRows.Count -ne $routeIds.Count) {
    throw "Audit registry does not contain every selected route: $($routeIds -join ', ')"
}

$enabledRouteRows = @($routeRows | Where-Object { $_.enabled })
if ($enabledRouteRows.Count -eq 0 -and -not $AllowDisabledAuditPath) {
    throw "Every selected audit path is disabled: $($routeIds -join ', '). Enable a route with set-audit-path-state.ps1 or pass -AllowDisabledAuditPath as an explicit preparation override."
}

$routePolicySummary = if ($enabledRouteRows.Count -gt 0) {
    "enabled: $($enabledRouteRows.id -join ', ')"
}
else {
    "disabled override accepted for preparation: $($routeIds -join ', ')"
}

if ([string]::IsNullOrWhiteSpace($PacketPath)) {
    $packetDirectory = Join-Path -Path $resolvedTargetProject -ChildPath ".audit\packets"
    $packetSlug = (Get-Date -Format "yyyyMMdd-HHmmss-fff") + "-" + [guid]::NewGuid().ToString("N").Substring(0, 8)
    $packetPath = Join-Path -Path $packetDirectory -ChildPath "audit-packet-$packetSlug.md"
}
else {
    $packetPath = (Resolve-Path -LiteralPath (Split-Path -Path $PacketPath -Parent)).Path + "\" + (Split-Path -Path $PacketPath -Leaf)
}

$buildSplat = @{
    ProjectPath = $resolvedTargetProject
    ScopeType = $ScopeType
    Summary = $Summary
    Question = $Question
    Check = $Check
    Reference = $Reference
    OutputPath = $packetPath
}

if (-not [string]::IsNullOrWhiteSpace($ScopeValue)) {
    $buildSplat["ScopeValue"] = $ScopeValue
}

$builtPacketPath = & $buildScript @buildSplat
$packetPath = [string]$builtPacketPath

$flowSummary = @(
    "External audit flow summary",
    "- mode: $Mode",
    "- target_project: $resolvedTargetProject",
    "- packet_path: $packetPath",
    "- route_policy: $routePolicySummary",
    "- apply: $Apply"
)

switch ($Mode) {
    "same-provider-subagent" {
        $flowSummary += "- same_provider: $SameProvider"
        if ($SameProvider -eq "claude") {
            $exportSplat = @{
                SkillRoot = $resolvedSkillRoot
                TargetProject = $resolvedTargetProject
            }

            if ($Apply) {
                $exportSplat["Apply"] = $true
            }

            if ($ForceOverwriteReviewer) {
                $exportSplat["ForceOverwriteReviewer"] = $true
            }

            $exportOutput = & $claudeExportScript @exportSplat
            $flowSummary += "- export: claude reviewer bundle"
            $flowSummary += ($exportOutput | ForEach-Object { "  $_" })
        }
        else {
            $flowSummary += "- export: none"
            $flowSummary += "- operator_step: run a read-only Codex parallel reviewer with the generated packet"
            $flowSummary += "- operator_step: save the Codex reviewer JSON and rerun this flow with -RawReviewPath"
            $flowSummary += "- note: use -Mode codex-exec instead when a scripted non-interactive runner is required"
        }
    }
    "tb2-template" {
        $exportSplat = @{
            SkillRoot = $resolvedSkillRoot
            TargetProject = $resolvedTargetProject
            AuditPacketPath = $packetPath
            ScopeType = switch ($ScopeType) {
                "WorkingTree" { "working-tree" }
                "Staged" { "staged" }
                "CommitRange" { "commit-range" }
                "Path" { "path" }
                default { "manual-question" }
            }
        }

        if (-not [string]::IsNullOrWhiteSpace($ScopeValue)) {
            $exportSplat["ScopeValue"] = $ScopeValue
        }

        if ($Apply) {
            $exportSplat["Apply"] = $true
        }

        $exportOutput = & $tb2ExportScript @exportSplat
        $flowSummary += "- export: tb2 reviewer request template(s)"
        $flowSummary += ($exportOutput | ForEach-Object { "  $_" })
        $flowSummary += "- operator_step: TB2 live reviewer execution was not performed by this skill"
        $flowSummary += "- operator_step: use the exact results_directory emitted by the TB2 export plan"
        $flowSummary += "- fallback_when_tb2_unavailable: rerun with -Mode same-provider-subagent for local subagent review; if that is unavailable, use -Mode external-web and save raw reviewer output for normalization"
    }
    "codex-exec" {
        $exportSplat = @{
            SkillRoot = $resolvedSkillRoot
            TargetProject = $resolvedTargetProject
            AuditPacketPath = $packetPath
            StartupGateAnswer = $StartupGateAnswer
        }

        if ($Apply) {
            $exportSplat["Apply"] = $true
        }

        $exportOutput = & $codexExecExportScript @exportSplat
        $flowSummary += "- export: codex exec request"
        $flowSummary += ($exportOutput | ForEach-Object { "  $_" })
        $flowSummary += "- operator_step: Codex exec reviewer execution was not performed by this export unless the generated runner is invoked separately"
    }
    "external-web" {
        $flowSummary += "- export: none"
        $flowSummary += "- operator_gate: inspect the packet redaction summary and approve the exact provider and model before submission"
        $flowSummary += "- operator_step: paste the packet into the chosen visible web reviewer"
        $flowSummary += "- operator_step: save raw reviewer output to a file and rerun this flow with -RawReviewPath"
    }
    "external-cli-mcp" {
        $flowSummary += "- export: none"
        $flowSummary += "- operator_step: send the packet to the chosen CLI or MCP reviewer"
        $flowSummary += "- operator_step: save raw reviewer output to a file and rerun this flow with -RawReviewPath"
    }
}

if (-not [string]::IsNullOrWhiteSpace($RawReviewPath)) {
    $resolvedRawReviewPath = (Resolve-Path -LiteralPath $RawReviewPath).Path
    $scopeLabel = switch ($ScopeType) {
        "CommitRange" { "commit-range: $ScopeValue" }
        "Path" { "path: $ScopeValue" }
        "Manual" {
            if ([string]::IsNullOrWhiteSpace($ScopeValue)) {
                "manual-question"
            }
            else {
                "manual-question: $ScopeValue"
            }
        }
        "Staged" { "staged" }
        default { "working-tree" }
    }

    $normalizeSplat = @{
        RawReviewPath = $resolvedRawReviewPath
        AuditMode = $Mode
        ProjectPath = $resolvedTargetProject
        Scope = $scopeLabel
        Reference = $Reference
        Disposition = $Disposition
        NextAction = $NextAction
    }

    if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
        $normalizeSplat["OutputPath"] = $ReportPath
    }

    if (-not [string]::IsNullOrWhiteSpace($ExpectedReviewersPath)) {
        $normalizeSplat["ExpectedReviewersPath"] = $ExpectedReviewersPath
    }

    $reportOutput = & $normalizeScript @normalizeSplat
    $flowSummary += "- normalized_report: $reportOutput"
}
else {
    $flowSummary += "- normalized_report: skipped"
}

Write-Output ($flowSummary -join [Environment]::NewLine)
