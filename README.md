# External Audit Orchestrator

[繁體中文](README.zh-TW.md)

> Repeatable external audit packets, reviewer routing, source attribution, and normalized findings for development-time review gates.

External Audit Orchestrator turns ad hoc "please review this" handoffs into a stable skill workflow. It builds audit packets from real project evidence, routes them through one supported reviewer mode, and normalizes reviewer output into a consistent audit report. The package is designed for local-first development, explicit provenance, and read-only review unless the user asks for auto-fix.

## Features

- **Audit packet builder** - captures scope, project context, git evidence, checks, questions, and reference inputs
- **Mode-specific routing** - supports `same-provider-subagent`, `external-web`, `external-cli-mcp`, `codex-exec`, and `tb2-template`
- **TB2 template export** - writes request artifacts for future TB2 reviewer handoff without claiming live execution
- **Claude reviewer bundle** - exports a read-only reviewer subagent template and optional settings hook
- **Report normalizer** - converts JSON-first or legacy Markdown reviewer output into one report shape
- **Source attribution guardrail** - requires local paths, URLs, and reasons for any outside reference used
- **Audit path registry** - keeps provider, service, maturity, execution boundary, and extension metadata in one canonical catalog
- **Operator control room** - searches audit routes, opens detailed dossiers, toggles local policy, and exports state without executing reviewers

## Architecture

```mermaid
flowchart LR
    A[Target project] --> B[build-audit-packet.ps1]
    B --> C[Audit packet]
    C --> D{Review mode}
    D --> E[Same-provider subagent]
    D --> F[External web reviewer]
    D --> G[External CLI or MCP]
    D --> H[Codex exec request]
    D --> J[TB2 request template]
    E --> I[Raw reviewer output]
    F --> I
    G --> I
    H --> M[Request artifact only]
    J --> M
    I --> K[normalize-audit-report.ps1]
    K --> L[Audit report]
```

## Installation

This repository is the standalone source package for the skill:

Clone or copy the repository to any local path, for example:

```text
C:\path\to\external-audit-orchestrator
```

Installed or projected consumer copies may live under paths such as:

```text
runtime/skills/external-audit-orchestrator
```

For package release, follow the checklist in [references/release-checklist.md](references/release-checklist.md).

## Quick Start

### PowerShell 7

PowerShell 7 (`pwsh`) is required. Windows PowerShell 5.1 is not a supported runtime.

```powershell
# 1. Point to the installed skill and the project to review.
$skillRoot = "C:\path\to\external-audit-orchestrator"
$targetProject = "C:\path\to\your-project"

# 2. Build a working-tree audit packet and prepare the default same-provider flow.
pwsh -NoProfile -File "$skillRoot\scripts\run-external-audit-flow.ps1" `
  -SkillRoot $skillRoot `
  -TargetProject $targetProject `
  -Mode same-provider-subagent `
  -SameProvider claude `
  -ScopeType WorkingTree `
  -Summary "Review the current working tree before acceptance." `
  -Question "Are there blocking bugs, security risks, or missing tests?" `
  -Check "Local tests were run before this audit."
```

### External Web Review

```powershell
$skillRoot = "C:\path\to\external-audit-orchestrator"
$targetProject = "C:\path\to\your-project"

pwsh -NoProfile -File "$skillRoot\scripts\run-external-audit-flow.ps1" `
  -SkillRoot $skillRoot `
  -TargetProject $targetProject `
  -Mode external-web `
  -AuditId external-web-chatgpt `
  -ScopeType Path `
  -ScopeValue "src/auth" `
  -Summary "Prepare a visible, human-supervised web review packet."
```

Copy the generated packet into the chosen web reviewer, save the raw reviewer response locally, then rerun the flow with `-RawReviewPath` to normalize the report.

External web mode requires an exact `-AuditId` so per-provider enabled/disabled policy is enforced before packet preparation.

### TB2 Template Export

```powershell
$skillRoot = "C:\path\to\external-audit-orchestrator"
$targetProject = "C:\path\to\your-project"

pwsh -NoProfile -File "$skillRoot\scripts\run-external-audit-flow.ps1" `
  -SkillRoot $skillRoot `
  -TargetProject $targetProject `
  -Mode tb2-template `
  -AllowDisabledAuditPath `
  -ScopeType WorkingTree `
  -Summary "Export TB2 request artifacts for future reviewer execution." `
  -Apply
```

TB2 is disabled by default until real-runtime evidence supports promotion. The example uses the explicit preparation-only override; alternatively, enable `tb2-template` with `set-audit-path-state.ps1`. Exported request JSON is not evidence that a reviewer ran.

## Command Reference

| Script | Description |
|---|---|
| `scripts/run-external-audit-flow.ps1` | Unified entrypoint for packet build, mode-specific export, and optional report normalization |
| `scripts/build-audit-packet.ps1` | Builds the Markdown audit packet from target project evidence |
| `scripts/normalize-audit-report.ps1` | Converts raw reviewer output into the standard audit report format |
| `scripts/export-tb2-audit-request.ps1` | Exports TB2 reviewer request JSON and manifest artifacts |
| `scripts/export-claude-reviewer-bundle.ps1` | Exports the Claude read-only reviewer template and settings snippet |
| `scripts/get-audit-catalog.ps1` | Searches the canonical audit path registry with optional local policy |
| `scripts/set-audit-path-state.ps1` | Dry-run-first per-project audit path enable/disable overrides |
| `scripts/export-audit-catalog-data.ps1` | Refreshes static catalog page data from the canonical registry |

## Modes

| Mode | Best For | Output |
|---|---|---|
| `same-provider-subagent` | Default review path - local subagent or parallel reviewer flow | Audit packet, reviewer output, normalized report when raw output exists |
| `external-web` | Visible, human-supervised review through a browser product | Audit packet and operator instructions; report after saved raw output |
| `external-cli-mcp` | Stable CLI or MCP reviewer toolchains | Audit packet and operator instructions; report after captured stdout or transcript |
| `codex-exec` | Scripted Codex reviewer request generation | Codex exec request artifacts; execution happens only when the generated runner is invoked |
| `tb2-template` | Traceable future TB2 reviewer handoff | TB2 request JSON and manifest; no live review claim |

## Core Workflow

```mermaid
stateDiagram-v2
    [*] --> Scope
    Scope --> Packet
    Packet --> Route
    Route --> Review
    Route --> TemplateExport
    Review --> Normalize
    TemplateExport --> ArchiveOnly
    Normalize --> Decide
    Decide --> Accept
    Decide --> FixAndRerun
    Decide --> Escalate
```

**Workflow:**

1. Determine scope: `WorkingTree`, `Staged`, `CommitRange`, `Path`, or `Manual`.
2. Build the audit packet with real evidence and concrete reviewer questions.
3. Choose exactly one mode unless the user requested multiple reviewer perspectives.
4. Keep the reviewer read-only unless auto-fix was explicitly requested.
5. Normalize raw reviewer output into the standard report shape.
6. Decide `accept`, `fix-and-rerun`, `escalate-to-human`, or `archive-only`.

## Tutorial

For a complete walkthrough, see [docs/USAGE.md](docs/USAGE.md).

For exact contracts, command boundaries, security checks, extension steps, and troubleshooting, see the [Detailed Reference](docs/REFERENCE.md).

## Documentation Map

- [Usage guide](docs/USAGE.md) - task-oriented walkthrough
- [Detailed reference](docs/REFERENCE.md) - scopes, modes, contracts, commands, policy, and troubleshooting
- [Audit path architecture](docs/AUDIT_PATH_ARCHITECTURE.md) - ownership and extension boundaries
- [Catalog UI](docs/AUDIT_CATALOG_UI.md) - search, detail, toggle, and accessibility design
- [TB2 contract](references/tb2-orchestrator-contract.md) - request, reviewer-set, and normalization boundaries
- [Security policy](SECURITY.md) - trust model, reporting, and sensitive-data boundary
- [Changelog](CHANGELOG.md) - release history

## Audit Path Catalog

Open [catalog/index.html](catalog/index.html) directly to inspect audit types, providers, services, execution boundaries, maturity, capabilities, and effective enabled state. The page stores switches locally and exports policy JSON; it never invokes a reviewer.

Architecture details: [Extensible Audit Path Architecture](docs/AUDIT_PATH_ARCHITECTURE.md) and [Audit Catalog UI](docs/AUDIT_CATALOG_UI.md).

## Testing

Run validation from this repository root:

```powershell
.\validation\run-smoke.ps1
```

The smoke test covers parser checks, audit packet generation, report normalization, TB2 request export, Claude bundle dry-run behavior, and unified flow runner output.

## AI-Assisted Development

This project was developed with AI assistance.

| Model | Role |
|---|---|
| OpenAI Codex | Documentation authoring, repository inspection, and README structure alignment |

> Warning: While the author has made every effort to review and validate the AI-generated code and documentation, no guarantee can be made regarding its correctness, security, or fitness for any particular purpose. Use at your own risk.

## License

[MIT](LICENSE)
