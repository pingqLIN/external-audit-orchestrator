# Release Checklist

Use this checklist before publishing or installing `external-audit-orchestrator` outside this repository.

## Scope

- Confirm the package version in `SKILL.md`.
- Confirm the commit message records the user-visible changes.
- Confirm `README.md` points to the current entrypoints and validation command.
- Confirm `LICENSE`, `SECURITY.md`, `CHANGELOG.md`, and their applicable companions are current.
- Confirm public documentation uses portable example paths rather than machine-local paths.
- Confirm no generated smoke artifacts are staged.
- Run `.\validation\run-smoke.ps1` before writing release artifacts.
- Confirm `catalog/audits-data.js` matches `registry/audits.json`.

## Validation

Run from the repository root:

```powershell
.\validation\run-smoke.ps1
```

The smoke test must pass before release. It covers:

- PowerShell parser checks for all skill scripts.
- Audit packet generation.
- Report normalization.
- TB2 request export.
- Claude reviewer bundle dry-run behavior.
- Unified flow runner output for same-provider, web, CLI/MCP, Codex exec, and TB2 template modes.
- Audit registry uniqueness, documentation targets, query/state behavior, and browser data synchronization.

## Provenance

Before releasing docs, templates, or reviewer prompts, check that source attribution remains explicit:

- Local cross-project references must include exact paths and reasons.
- Official docs must include URLs and reasons.
- Public skills or repositories must include URLs or repository names and reasons.
- Do not hide provenance in an appendix-only note.

## Public Content Hygiene

- Keep development plans, machine-specific validation notes, raw reviewer output, and local audit packets out of tracked release artifacts.
- Scan tracked files for secret prefixes and sensitive filenames before push.
- Confirm `.audit/`, `.playwright-cli/`, `.del/`, and `docs/local/` remain ignored.
- Confirm the target repository, branch, and visibility immediately before publication.

## Packaging Boundary

The package root for installation is this repository root:

```text
<external-audit-orchestrator-root>
```

Do not package temporary smoke artifacts. The smoke runner uses the operating system temp directory and cleans it after successful execution.

## Maturity Gate

- `same-provider-subagent`: allowed as the default path.
- `external-web`: allowed as a visible, human-supervised operator path.
- `external-cli-mcp`: document-only unless a concrete target toolchain is supplied.
- `codex-exec`: allowed as request export; execution requires invoking the generated runner and normalizing saved raw output.
- `tb2-template`: template-only until the specific provider profile is validated in the real TB2 runtime.

If the release target does not have TB2 live reviewer tools, use `same-provider-subagent` as the default review fallback. If no local subagent path exists, use `external-web` and normalize the saved raw reviewer output before acceptance.
