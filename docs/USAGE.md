# External Audit Orchestrator Usage Guide

[繁體中文](USAGE.zh-TW.md)

This guide walks through the practical path for using External Audit Orchestrator in a local development session.

Runtime requirement: PowerShell 7 (`pwsh`). Windows PowerShell 5.1 is not supported.

## 1. Choose The Review Scope

| Scope Type | Use When | Required Value |
|---|---|---|
| `WorkingTree` | Review staged and unstaged tracked changes; inventory untracked names without embedding their content | None |
| `Staged` | Review only staged changes before commit | None |
| `CommitRange` | Review a historical or branch range | `base..head` |
| `Path` | Review one folder or file surface | Relative path such as `src/auth` |
| `Manual` | Ask a design, release, or process question | Short question text |

Prefer the smallest scope that still contains the real risk. A narrow packet is easier for an external reviewer to inspect accurately.

## 2. Choose One Mode

| Mode | Choose It When | Stop Condition |
|---|---|---|
| `same-provider-subagent` | A local Codex or Claude reviewer path is available | Reviewer returns raw output |
| `external-web` | The user wants visible browser-based review | Raw web response is saved locally |
| `external-cli-mcp` | A stable reviewer CLI or MCP tool exists | stdout or transcript is captured |
| `codex-exec` | A scripted Codex reviewer request is desired | Request artifacts are exported; execution is explicit |
| `tb2-template` | The goal is future TB2 handoff | Request JSON is exported |

Do not treat `tb2-template` as a completed audit. It creates handoff artifacts only.

## 3. Build A Packet

```powershell
$skillRoot = "C:\path\to\external-audit-orchestrator"
$targetProject = "C:\path\to\your-project"

pwsh -NoProfile -File "$skillRoot\scripts\build-audit-packet.ps1" `
  -ProjectPath $targetProject `
  -ScopeType WorkingTree `
  -Summary "Review the current working tree before acceptance." `
  -Question @("Are there blocking bugs or regressions?", "Are tests or rollback notes missing?") `
  -Check "npm test passed locally." `
  -Reference "local-project|C:\path\to\reference-project|consulted for reviewer packet shape"
```

The generated packet includes:

- `Audit Goal`
- `Scope`
- `Project Context`
- `Change Evidence`
- `Checks Already Run`
- `Questions For Reviewer`
- `Reference Inputs`
- `Expected Output Format`

## 4. Run The Default Flow

Use the unified runner when you want one command to build the packet and prepare the selected review path.

```powershell
$skillRoot = "C:\path\to\external-audit-orchestrator"
$targetProject = "C:\path\to\your-project"

pwsh -NoProfile -File "$skillRoot\scripts\run-external-audit-flow.ps1" `
  -SkillRoot $skillRoot `
  -TargetProject $targetProject `
  -Mode same-provider-subagent `
  -SameProvider claude `
  -ScopeType WorkingTree `
  -Summary "Review the current implementation batch." `
  -Question @("Are there any P0/P1 bugs?", "Is the validation evidence sufficient?")
```

If the reviewer output is produced later, save it to a local file and normalize it:

Use `-SameProvider codex` to prepare a packet for a parallel Codex reviewer without exporting Claude assets. Use the separate `codex-exec` mode when you need a generated non-interactive runner.

If a different `.claude/agents/code-reviewer.md` already exists, `-Apply` stops instead of overwriting it. `-ForceOverwriteReviewer` is an explicit replacement gate and preserves a timestamped backup.

```powershell
pwsh -NoProfile -File "$skillRoot\scripts\run-external-audit-flow.ps1" `
  -SkillRoot $skillRoot `
  -TargetProject $targetProject `
  -Mode same-provider-subagent `
  -ScopeType WorkingTree `
  -RawReviewPath "$targetProject\.audit\raw-review.json" `
  -Disposition auto
```

## 5. Use External Web Review

Use this path when the review must remain visible and human-supervised.

```powershell
pwsh -NoProfile -File "$skillRoot\scripts\run-external-audit-flow.ps1" `
  -SkillRoot $skillRoot `
  -TargetProject $targetProject `
  -Mode external-web `
  -AuditId external-web-chatgpt `
  -ScopeType Path `
  -ScopeValue "src/auth" `
  -Summary "Prepare a web reviewer packet for the auth changes."
```

Then:

1. Open the generated audit packet.
2. Paste it into the selected web reviewer.
3. Ask for read-only findings only.
4. Save the raw response under the target project, for example `.audit/raw-review.md`.
5. Normalize that saved response with `-RawReviewPath`.

`-AuditId` is required for external web mode so a disabled provider cannot be bypassed merely because another web route remains enabled.

## 6. Export A TB2 Request Template

Use TB2 template mode when you want traceable request artifacts for a later TB2 reviewer run.

```powershell
pwsh -NoProfile -File "$skillRoot\scripts\run-external-audit-flow.ps1" `
  -SkillRoot $skillRoot `
  -TargetProject $targetProject `
  -Mode tb2-template `
  -AllowDisabledAuditPath `
  -ScopeType CommitRange `
  -ScopeValue "main..HEAD" `
  -Summary "Export TB2 request artifacts for branch review." `
  -Apply
```

TB2 is disabled by registry default. `-AllowDisabledAuditPath` is an explicit preparation-only override; use `set-audit-path-state.ps1` when the project should persistently enable the route. The request references the packet path and `packet_sha256` instead of embedding the full packet. Use embedded transport only when the operator accepts the sensitivity risk.

## 7. Normalize Reviewer Output Directly

When you already have raw reviewer output, run the normalizer directly.

```powershell
pwsh -NoProfile -File "$skillRoot\scripts\normalize-audit-report.ps1" `
  -RawReviewPath "$targetProject\.audit\raw-review.json" `
  -AuditMode same-provider-subagent `
  -ProjectPath $targetProject `
  -Scope "working-tree" `
  -Disposition auto `
  -NextAction "Fix warning-or-higher findings, then rerun the audit."
```

The report should include findings ordered by severity, assumptions, reference inputs, disposition, and the exact next action.

## 8. Export Codex Exec Request

Use this path when the reviewer should be Codex in a scripted or CI-style workflow.

```powershell
pwsh -NoProfile -File "$skillRoot\scripts\run-external-audit-flow.ps1" `
  -SkillRoot $skillRoot `
  -TargetProject $targetProject `
  -Mode codex-exec `
  -ScopeType WorkingTree `
  -StartupGateAnswer Y `
  -Summary "Export a Codex exec reviewer request." `
  -Apply
```

The flow exports request artifacts. A completed review requires invoking the generated runner, saving the raw output, and normalizing it with `-RawReviewPath` plus the original trusted `.audit` packet path through `-PacketPath` (or `-ExpectedPacketPath` when invoking the normalizer directly).

## 9. Release Validation

Before publishing or installing the package outside the repository, run the smoke test from this repository root.

```powershell
.\validation\run-smoke.ps1
```

Also check that generated smoke artifacts are not staged and that `README.md`, `README.zh-TW.md`, and this guide still match the current scripts and references.

## 10. Discover And Control Audit Paths

Open `catalog/index.html` to search registered audit routes by path, provider, service, mode, or capability. Route switches are browser-local and can export an `audit-paths.json` policy file.

For command-line discovery and local project policy:

```powershell
.\scripts\get-audit-catalog.ps1 -Search "OpenAI" -EnabledOnly

.\scripts\set-audit-path-state.ps1 `
  -TargetProject $targetProject `
  -AuditId tb2-template `
  -State enabled `
  -Apply
```

See [Extensible Audit Path Architecture](AUDIT_PATH_ARCHITECTURE.md) and [Audit Catalog UI](AUDIT_CATALOG_UI.md).
