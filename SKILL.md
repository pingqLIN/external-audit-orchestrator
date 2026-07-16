---
name: external-audit-orchestrator
description: Standardize development-time external audit workflows. Use when a project requires another agent or external AI service to audit changes before acceptance, or when the user wants a fixed procedure for preparing audit packets, routing reviews to Claude/Codex/web/CLI/TB2 paths, and preserving explicit source attribution for cross-project references.
runtime_support_files: true
---

# External Audit Orchestrator

Use this skill to turn ad hoc external review into a repeatable procedure.

Package version: `0.2.0`

Runtime requirement: PowerShell 7 (`pwsh`).

Release checklist: `references/release-checklist.md`

This skill is for orchestration, not for doing the code review itself. Its job is to:

- choose the right audit mode
- prepare a consistent audit packet
- route the packet to a reviewer path
- require explicit source attribution when other projects or obvious references are used
- normalize findings into one report shape

## Required rules

1. If you used another local project, external repository, official documentation, article, or obvious reference to shape the audit or recommendation, record it in `Reference Inputs`.
2. For local cross-project references, include the exact path and the reason it was consulted.
3. For web references, include the URL and why it mattered.
4. Do not present external or cross-project conclusions as if they came from the current project alone.

Read [references/reference-sources.md](references/reference-sources.md) if you need the current baseline source inventory for this skill package.
Read [references/source-attribution-policy.md](references/source-attribution-policy.md) before producing any final audit report.
Read [references/install-claude-same-provider.md](references/install-claude-same-provider.md) when the chosen mode is Claude Code same-provider audit.
Read [references/install-tb2-template.md](references/install-tb2-template.md) when the chosen mode is TB2 template export.
Read [references/mode-codex-exec.md](references/mode-codex-exec.md) when the chosen mode is Codex non-interactive audit.
Read [references/tb2-orchestrator-contract.md](references/tb2-orchestrator-contract.md) when changing the TB2 request/export/normalization contract.

## Audit modes

Choose one mode only unless the user explicitly wants comparison across multiple reviewers.

- Same-provider parallel or subagent audit:
  Use [references/mode-same-provider.md](references/mode-same-provider.md)
- External web audit:
  Use [references/mode-web-manual.md](references/mode-web-manual.md)
- External CLI or MCP audit:
  Use [references/mode-cli-mcp.md](references/mode-cli-mcp.md)
- Codex non-interactive audit:
  Use [references/mode-codex-exec.md](references/mode-codex-exec.md)
- TB2 audit template:
  Use [references/mode-tb2.md](references/mode-tb2.md)

## Core workflow

1. Determine scope.
   - `working-tree`
   - `staged`
   - `commit-range`
   - `path`
   - `manual-question`

2. Build the audit packet.
   - Use `scripts/build-audit-packet.ps1`
   - Follow the shape in [references/audit-packet-format.md](references/audit-packet-format.md)
   - Prefer [scripts/run-external-audit-flow.ps1](scripts/run-external-audit-flow.ps1) when you want one entrypoint for packet build plus mode-specific export

3. Choose the review path.
   - Same-provider if the user wants the most stable default path
   - Codex exec if the reviewer should be Codex in a scripted or CI-style workflow
   - Web if the user wants visible human-supervised review
   - CLI/MCP if the user already has an external toolchain
   - TB2 template export if the goal is traceable external process orchestration and live TB2 reviewer tools are handled outside this skill

4. Run the audit as read-only unless the user explicitly asked for auto-fix.

5. Normalize the result into one report.
   - Use the required output contract in [references/report-format.md](references/report-format.md)
   - Prefer [scripts/normalize-audit-report.ps1](scripts/normalize-audit-report.ps1) when converting raw reviewer output into the standard report shape
   - Always include `Reference Inputs`

6. Decide next action.
   - `accept`
   - `fix-and-rerun`
   - `escalate-to-human`
   - `archive-only`

## Audit path registry and control surface

- Canonical path inventory: [registry/audits.json](registry/audits.json)
- Registry schema: [registry/audit-catalog.schema.json](registry/audit-catalog.schema.json)
- Search and effective-state query: [scripts/get-audit-catalog.ps1](scripts/get-audit-catalog.ps1)
- Dry-run-first local state changes: [scripts/set-audit-path-state.ps1](scripts/set-audit-path-state.ps1)
- Searchable operator page: [catalog/index.html](catalog/index.html)

Use the registry before adding another provider branch. Keep discovery metadata and policy defaults in the registry, provider behavior in a path adapter, and reviewer output in the canonical result contract.

## Assets

- Claude reviewer subagent template:
  [assets/claude/code-reviewer.md](assets/claude/code-reviewer.md)
- Claude hook config example:
  [assets/claude/settings.audit.json](assets/claude/settings.audit.json)
- Audit report template:
  [assets/report/external-audit-report.template.md](assets/report/external-audit-report.template.md)
- Codex exec audit report schema:
  [assets/codex/audit-report.schema.json](assets/codex/audit-report.schema.json)
- Web prompt template:
  [assets/web/external-audit-request.md](assets/web/external-audit-request.md)

## Script

- Packet builder:
  [scripts/build-audit-packet.ps1](scripts/build-audit-packet.ps1)
- TB2 execution evidence adapter:
  [scripts/convert-tb2-execution-evidence.ps1](scripts/convert-tb2-execution-evidence.ps1)
- Claude bundle exporter:
  [scripts/export-claude-reviewer-bundle.ps1](scripts/export-claude-reviewer-bundle.ps1)
- Audit report normalizer:
  [scripts/normalize-audit-report.ps1](scripts/normalize-audit-report.ps1)
- Codex exec request exporter:
  [scripts/export-codex-exec-request.ps1](scripts/export-codex-exec-request.ps1)
- TB2 request exporter:
  [scripts/export-tb2-audit-request.ps1](scripts/export-tb2-audit-request.ps1)
- Unified flow runner:
  [scripts/run-external-audit-flow.ps1](scripts/run-external-audit-flow.ps1)
- Audit catalog query:
  [scripts/get-audit-catalog.ps1](scripts/get-audit-catalog.ps1)
- Audit path state manager:
  [scripts/set-audit-path-state.ps1](scripts/set-audit-path-state.ps1)
- Browser data exporter:
  [scripts/export-audit-catalog-data.ps1](scripts/export-audit-catalog-data.ps1)

## Maturity guardrails

- Prefer same-provider or web-manual mode first.
- For external-web delivery, do not treat an open browser window as an executable reviewer path unless the runtime can control that exact authenticated provider context and the requested model is selectable.
- Prefer `codex-exec` over TB2 `codex` when the reviewer should be Codex and the operator wants non-interactive automation.
- Treat TB2 `claude` and `codex` profiles as reusable templates, not fully proven production reviewers, until the user validates those profiles in their real runtime.
- Treat TB2 mode in this skill as request artifact export unless live TB2 reviewer tools are explicitly available in the runtime.
- Do not treat exported TB2 request JSON as evidence that a reviewer ran.
- Do not hide source provenance. If another project materially influenced the audit, cite it every time.
