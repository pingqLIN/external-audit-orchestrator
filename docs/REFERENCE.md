# External Audit Orchestrator Reference

[繁體中文](REFERENCE.zh-tw.md)

This is the detailed operator and integrator reference for version 0.2.0. Start with the [README](../README.md) for the shortest path and use this document when you need exact scope, mode, artifact, policy, or extension behavior.

## 1. System Model

The workflow has six independent stages:

1. **Scope** selects the evidence surface.
2. **Packet** captures project evidence, checks, questions, and reference inputs.
3. **Route** prepares one reviewer path.
4. **Review** produces raw reviewer output outside the packet builder.
5. **Normalize** validates reviewer results and determines disposition.
6. **Policy** controls which registered paths are enabled for an operator project.

Exporting a packet or request does not mean a reviewer ran. Enabling a path does not bypass its operator gate.

## 2. Scope Types

| Scope | Evidence | Important limitation |
|---|---|---|
| `WorkingTree` | Staged and unstaged tracked diffs plus untracked names | Untracked contents are not embedded automatically |
| `Staged` | Index diff only | Working-tree changes are excluded |
| `CommitRange` | Git diff for the supplied revision range | The range must resolve in the target repository |
| `Path` | Tracked diff for one relative path plus untracked inventory | The reviewer must not infer evidence outside the path |
| `Manual` | Operator question without an automatic Git diff | Assumptions and missing evidence must remain explicit |

Packet diffs are redacted for common secret-bearing assignments, Authorization schemes such as Bearer and Basic, known token prefixes, PEM/OpenSSH private-key blocks, long key-like material, and sensitive-file paths. This is not a substitute for operator inspection or a dedicated secret scanner.

When no output path is supplied, packets and normalized reports are stored under `.audit/packets/` and `.audit/reports/`. A shared isolation helper creates `.audit/.gitignore` when absent and fails closed when existing Git ignore rules do not cover both the sentinel and generated evidence. Codex exec runners use `--ephemeral` to prevent local rollout-file persistence; provider-side processing and retention remain governed by provider policy and operator approval.

All packet and report destinations are guarded, including custom paths outside `.audit`. Tracked files, directories, and reparse-point paths are rejected. Existing untracked files require `-ForceOverwrite`, which first preserves a timestamped sibling backup.

## 3. Audit Modes

### Same-provider subagent

Use `-SameProvider claude` to preview or install the Claude reviewer bundle. Installation is dry-run by default. If a different reviewer file exists, apply stops. `-ForceOverwriteReviewer` is the explicit replacement gate and preserves a timestamped backup.

Use `-SameProvider codex` to produce a packet and Codex parallel-reviewer instructions without writing Claude files.

### External web

The flow generates a packet and operator instructions. The operator must verify the exact authenticated browser context, selected provider, and selected model before submission. Save the raw response locally and normalize it afterward.

### External CLI or MCP

This is an adapter boundary. The repository does not assume one universal CLI or MCP call. Capture the exact tool, argument summary, and raw result path in the audit evidence.

### Codex exec

`codex-exec` exports a prompt, canonical JSON schema, and local runner. Export and execution are separate actions. The generated runner uses an explicit sandbox and writes the last reviewer message to a local file.

Default Codex and TB2 exports use immutable per-run directories. Completed wrappers bind `packet_path`, `packet_sha256`, `request_id`, and `correlation_id`. Codex normalization requires operator-supplied `-ExpectedPacketPath` (or unified-flow `-PacketPath`) confined to the target project's `.audit` root; only that trusted local path is dereferenced and hashed. Reviewer-controlled paths are compared as inert strings. TB2 normalization uses exact manifest provenance without dereferencing reviewer paths. Stale results cannot satisfy a newer run. Supplying `-RawReviewPath` to the unified flow performs normalization only and does not silently create a new packet.

Automated `codex-exec` normalization requires a bound wrapper; `tb2-template` additionally requires a valid request manifest. Run and correlation IDs are filename-safe, path-confined, and single-use. Route enablement gates preparation, while existing evidence may always be normalized read-only.

### TB2 template

TB2 mode exports one or three request files and a manifest. Live execution belongs to the TB2 runtime and is unavailable unless its reviewed runtime tools are present. See the [TB2 contract](../references/tb2-orchestrator-contract.md).

`convert-tb2-execution-evidence.ps1` adapts a TB2 transport-evidence export into an `orchestrator_evidence_input` document. Its next consumer is packet preparation or operator analysis; it is not a canonical reviewer result and must not be passed directly to the report normalizer.

## 4. Canonical Reviewer Result

Every structured reviewer returns:

```json
{
  "reviewer_id": "engineering-review",
  "verdict": "fix-and-rerun",
  "findings": [
    {
      "severity": "Warning",
      "title": "Missing negative-path test",
      "location": "validation/run-smoke.ps1",
      "risk": "A failed reviewer may be accepted without regression coverage.",
      "recommended_action": "Add a timeout or invalid-result assertion."
    }
  ],
  "assumptions": [],
  "reference_inputs_used": [],
  "confidence": 0.9,
  "requires_rerun": true
}
```

Allowed severities are `Critical`, `Warning`, and `Suggestion`. Allowed verdicts are `accept`, `fix-and-rerun`, `escalate-to-human`, and `archive-only`.

Disposition safety precedence is evidence-driven:

- non-completed reviewer → no acceptance
- reviewer rerun verdict or Warning-or-higher finding → `fix-and-rerun`
- reviewer escalation → `escalate-to-human`
- clean completed results → `accept`
- operator `archive-only` → archive without approval

An explicit `-Disposition accept` cannot override failed or material reviewer evidence.

Caller-supplied `-NextAction` is honored only when the final disposition is `accept`. Blocking, escalation, and archive outcomes always receive a disposition-derived action so instructions cannot contradict the safety result.

## 5. Audit Path Registry

`registry/audits.json` is the canonical catalog. Every entry identifies:

- stable ID and display name
- mode and path type
- provider and service
- description and documentation
- maturity and execution state
- default enabled state and operator-gate requirement
- entrypoint, capabilities, and tags

The JSON schema is `registry/audit-catalog.schema.json`. IDs are stable policy keys; changing one requires migration of local overrides.

Refresh the static browser data after any registry change:

```powershell
.\scripts\export-audit-catalog-data.ps1 -Apply
```

Smoke validation compares every generated browser field with the canonical registry.

## 6. Path Discovery And Local Policy

Query the registry. Text search covers scalar metadata, capabilities, tags, maturity, and execution state; returned objects preserve operational gate fields:

```powershell
.\scripts\get-audit-catalog.ps1 -Search "OpenAI"
.\scripts\get-audit-catalog.ps1 -Provider Anthropic -EnabledOnly
.\scripts\get-audit-catalog.ps1 -Mode external-web -AsJson
```

Preview a local override:

```powershell
.\scripts\set-audit-path-state.ps1 `
  -TargetProject "C:\path\to\target-project" `
  -AuditId tb2-template `
  -State enabled
```

Add `-Apply` to write `.audit/config/audit-paths.json`. Use `-State default` to remove the override and restore the registry default.

Policy loading is fail-closed: version, top-level fields, audit IDs, and `enabled`/`disabled` values are validated before effective state is computed. Malformed policy never falls back to registry defaults.

`run-external-audit-flow.ps1` enforces this effective state before packet creation. If all selected routes are disabled, preparation stops. `-AllowDisabledAuditPath` is an explicit, reported preparation override; it does not authorize reviewer execution or external delivery. External web mode requires `-AuditId` because provider policy must be exact.

The [Audit Path Control Room](../catalog/index.html) offers the same discovery model in a static page. Browser switches persist to local storage and export compatible policy JSON; the page does not execute reviewers or mutate the repository.

Browser override state is sanitized against current registry IDs and the `enabled`/`disabled` enum before local persistence or export, so stale or malformed entries are not emitted.

## 7. Command Reference

| Script | Mutation boundary | Output |
|---|---|---|
| `build-audit-packet.ps1` | Writes the selected packet path | Markdown audit packet |
| `run-external-audit-flow.ps1` | Builds a packet during preparation; `-RawReviewPath` normalization-only processing skips packet creation | Flow summary and artifacts |
| `normalize-audit-report.ps1` | Writes one normalized report | Markdown audit report |
| `export-claude-reviewer-bundle.ps1` | Dry-run unless `-Apply` | Reviewer asset and merged settings |
| `export-codex-exec-request.ps1` | Dry-run unless `-Apply` | Prompt, schema, and runner |
| `export-tb2-audit-request.ps1` | Dry-run unless `-Apply` | Request JSON and manifest |
| `convert-tb2-execution-evidence.ps1` | Writes only when an output path is supplied | Orchestrator evidence-input document |
| `ensure-safe-output-destination.ps1` | Guard helper; may create no artifacts | Destination validation and optional backup |
| `ensure-audit-artifact-isolation.ps1` | Guard helper; creates a sentinel only when absent | Fail-closed `.audit` isolation validation |
| `get-trusted-audit-packet.ps1` | Read-only guard; rejects UNC, URI, cross-root, ancestor-link, and leaf-link packets | Canonical packet path, SHA-256, and optional content |
| `get-audit-catalog.ps1` | Read-only | Objects or JSON |
| `set-audit-path-state.ps1` | Dry-run unless `-Apply` | Local policy JSON |
| `export-audit-catalog-data.ps1` | Dry-run unless `-Apply` | Generated browser data |

Each generated Codex run directory is single-use. Before invoking Codex, the runner atomically creates `started.json`; any existing start, final, or partial evidence blocks another invocation. It writes result artifacts through same-directory temporary files and moves `completed.json` into place last as the completion marker. Preserve a failed or partial run directory for diagnosis and export a new run ID instead of rerunning it.

Export also binds SHA-256 hashes for `prompt.md` and `audit-report.schema.json`. The runner verifies both inputs before writing `started.json`, so post-export prompt or schema changes cannot inherit the original packet provenance.

Single-use protection applies to default and custom Codex/TB2 output locations. Existing owned prompts, schemas, runners, requests, manifests, or result markers are never replaced. TB2 normalization accepts only the exact `external-audit-orchestrator.tb2.request-manifest.v1` contract and rejects missing, unknown, or additional manifest fields.

Audit artifact isolation is preflight-first: destination confinement, reparse points, Git ownership, and existing ignore coverage are checked before `.audit` or its sentinel can be created. A tracked sentinel deleted from the worktree is treated as user-owned deletion and is never recreated. Claude bundle, local-state, catalog export, report, packet, Codex, and TB2 mutation surfaces use the same link/collision preflight model; custom existing files require a backup-preserving force gate.

The normalizer and both direct request exporters share one trusted-packet validator. Packet files must be regular non-link files under the target project's `.audit` root; TB2 path-reference export hashes the validated file without reading its body.

TB2 normalization accepts only the exported regular non-link manifest at `.audit/tb2/runs/<correlation-id>/requests/manifest.json`. A manifest copied into results is untrusted and ignored. Project, mode, path correlation, request records, trusted packet path, and recomputed packet hash must all match. Filename-only relative single-reviewer output is resolved against the current PowerShell location so its request and manifest remain together.

Use `Get-Help .\scripts\<name>.ps1 -Detailed` or inspect the parameter block for exact optional values.

## 8. Source Attribution

Reference entries use this command-line shape:

```text
kind|target|reason
```

Examples:

```powershell
-Reference "local-project|C:\path\to\reference-project|compared the adapter boundary"
-Reference "official-doc|https://example.com/reference|confirmed the provider execution contract"
```

List only sources actually used. Local cross-project references require an exact path and reason. Web references require a direct URL and reason.

## 9. Security And Privacy Checklist

Before external delivery or public push:

1. Inspect the packet redaction summary.
2. Review tracked files with a scoped secret scanner.
3. Confirm untracked files are intentionally excluded or supplied.
4. Confirm the exact external service and model.
5. Keep `.audit/` and browser automation artifacts untracked.
6. Never treat a request artifact as reviewer execution evidence.
7. Preserve timeout, invalid, and failed reviewer states in the report.

Normalization enforces the canonical reviewer-result schema and, when a TB2 manifest is available, the exact expected reviewer set. Empty arrays, missing, duplicate, unexpected, or malformed reviewer results cannot resolve to `accept`. Reviewer-provided strings are escaped and flattened before Markdown rendering, and path-scoped packets constrain status, diffs, and untracked-file inventory to the requested path.

Legacy Markdown remains a compatibility input. Its `Reference Inputs Used` bullets must use `- kind: target - reason`; valid entries are converted to canonical reference objects, while malformed provenance invalidates the reviewer result instead of disappearing silently.

See [SECURITY.md](../SECURITY.md) for reporting and trust-boundary policy.

## 10. Validation And Release

Run the release gate from the repository root:

```powershell
.\validation\run-smoke.ps1
```

The suite covers PowerShell parsing, registry/browser synchronization, packet evidence and redaction, path-scope privacy, JSON-safe TB2 export, reviewer-set completeness, strict schema rejection, Markdown injection containment, Claude collision behavior, Codex schema normalization, disposition precedence, and every unified mode branch.

Before publication, also run `git diff --check`, validate local Markdown links, scan tracked files for secret prefixes and private planning content, confirm the remote and visibility, and verify the remote commit after push.

## 11. Adding A New Route

1. Add a unique registry entry.
2. Reuse an existing mode or add one isolated adapter.
3. Preserve the canonical reviewer-result contract.
4. Document provider, service, maturity, execution, gate, and attribution boundaries.
5. Regenerate browser data.
6. Add query, routing, negative-path, and normalization coverage.
7. Keep experimental or unvalidated paths disabled by default.
8. Run smoke and a read-only reviewer before acceptance.

See [Extensible Audit Path Architecture](AUDIT_PATH_ARCHITECTURE.md) for the ownership and rollback model.

## 12. Troubleshooting

- **Packet misses untracked content:** stage the file or provide an explicitly approved artifact; names-only is intentional.
- **Claude reviewer collision:** inspect the existing file; use the force gate only when replacement and backup are intended.
- **Codex request exists but no report:** run the generated reviewer separately, save its JSON, then normalize it.
- **TB2 request exists but no reviewer status:** live runtime execution did not occur.
- **Catalog page looks stale:** regenerate `catalog/audits-data.js` and rerun smoke.
- **Unsafe accept is refused:** inspect reviewer status, verdict, rerun flag, and Warning-or-higher findings.
