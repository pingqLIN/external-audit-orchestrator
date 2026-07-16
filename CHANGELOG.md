# Changelog

[繁體中文](CHANGELOG.zh-tw.md)

All notable changes to this project are documented here.

## 0.2.0 - 2026-07-17

### Added

- Canonical audit-path registry and JSON schema.
- Searchable static Audit Path Control Room with provider/mode filters, route dossiers, local switches, persistence, and policy export.
- Dry-run-first CLI commands for catalog queries, per-project path state, and browser-data generation.
- English and Traditional Chinese architecture, UI, security, and detailed reference documentation.
- Windows GitHub Actions smoke validation.

### Changed

- Unified the Codex output schema with the canonical reviewer-result contract.
- Made disposition safety evidence-driven: incomplete reviewers, reviewer rerun verdicts, and Warning-or-higher findings cannot be overridden to `accept`.
- Expanded `WorkingTree` evidence to include staged and unstaged tracked diffs plus an explicit untracked-file inventory.
- Added prompt-injection boundaries and common secret-bearing-line redaction to reviewer paths.
- Added explicit Claude/Codex same-provider routing.
- Made Claude reviewer installation collision-safe with an explicit, backup-preserving force gate.
- Generalized browser automation boundary guidance and added a Traditional Chinese companion.
- Hardened reviewer normalization with exact manifest completeness, strict schema validation, duplicate rejection, and Markdown-safe rendering.
- Replaced TB2 string-template interpolation with structured JSON serialization and constrained path-scoped Git evidence to the requested path.
- Moved default packet and report artifacts under fail-closed `.audit/` isolation and made Codex exec local rollout-file persistence ephemeral by default.
- Expanded catalog CLI search and output to cover array metadata and operational gate fields; fixed the catalog dialog accessible name.
- Removed the obsolete standalone TB2 placeholder template in favor of the structured exporter contract.
- Enforced local audit-path policy in the unified runner with exact-route selection and an explicit disabled-route preparation override.
- Declared PowerShell 7 as the supported runtime across executable documentation.
- Added full registry-schema contract checks and isolated artifact-boundary tests.
- Aligned web and Claude reviewer prompts to the exact canonical JSON result contract and unified documented attribution kinds.
- Added the Traditional Chinese TB2 contract companion and updated the Claude hook to PowerShell 7.
- Enforced exact provider selection for web routes and stabilized catalog JSON output as an array for zero, one, or many matches.
- Preserved reviewer escalation over incomplete-result fallback and enforced TB2 manifest completeness for single-file results.
- Made blocking dispositions own their Next Action and documented the TB2 evidence adapter's actual orchestrator-input contract.
- Added guarded custom output replacement with tracked/link rejection and backup-preserving `-ForceOverwrite`.
- Bound every web catalog entrypoint to its exact route ID and sanitized browser overrides before persistence/export.
- Made tracked-destination detection case-aware on Windows and preserved canonical provenance from legacy Markdown reviews.
- Bound Codex/TB2 results to immutable per-run packet hashes and request identifiers; normalization-only flows no longer rebuild packets.
- Removed Bash from the read-only Claude reviewer and documented inherited parent-permission limits.
- Added Authorization-scheme redaction, mandatory automated-mode provenance, immutable path-confined run IDs, exact TB2 result paths, and policy-independent normalization-only processing.
- Hardened Authorization assignment redaction, wrapper state consistency, single-use atomic Codex result finalization, and packet-creation guard ordering.
- Added an atomic pre-execution Codex start marker so interrupted runs remain immutable and auditable.
- Closed punctuation-bearing secret assignment gaps, custom-output overwrite paths, preflight mutation ordering, and incompatible TB2 manifest acceptance.
- Removed reviewer-controlled path dereferencing, unified remaining mutation guards, preserved explicit human escalation over archival verdicts, and added multiline structured-secret redaction.
- Centralized trusted packet validation across normalization and exporters, rejected packet-leaf links, avoided TB2 path-reference body reads, and redacted complete indentation-scoped secret blocks.
- Bound TB2 normalization to exported request manifests, covered YAML scalar modifiers/comments, fixed relative single-reviewer output cohesion, and added prompt/schema integrity binding.

### Security

- Added packet trust-boundary instructions across web, Claude, Codex, and TB2 reviewer prompts.
- Added public artifact ignore rules and pre-publication guidance.
- Prevented unsafe manual disposition overrides from converting failed reviews into acceptance.
- Prevented partial reviewer sets, malformed JSON contracts, reviewer Markdown injection, and path-scope filename leakage from producing misleading reports.
- Tightened token-prefix boundaries and removed sensitive tracked paths from redacted diff headers.
- Hardened sensitive-path handling for Git-quoted and non-ASCII tracked, renamed, and untracked filenames.
- Added PEM/OpenSSH private-key material redaction, fail-closed route-policy validation, and fully self-hidden `.audit` sentinels.
- Centralized audit-artifact isolation with existing-rule verification and hardened whole-patch redaction for sensitive-to-benign renames.
- Rejected tracked or link-traversing `.audit` destinations before any artifact write.
