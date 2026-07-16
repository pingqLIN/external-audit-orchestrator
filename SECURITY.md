# Security Policy

[繁體中文](SECURITY.zh-tw.md)

## Supported Version

Security fixes are applied to the latest release on `main`. Older snapshots may not receive backports.

## Reporting A Vulnerability

Do not open a public issue containing credentials, private audit packets, reviewer transcripts, or exploit details that would expose another project. Use GitHub's private vulnerability reporting feature when available, or contact the repository owner privately through the profile contact information.

Include only the minimum evidence required to reproduce the issue. Redact tokens, cookies, credentials, private paths, and client data.

## Trust Model

External Audit Orchestrator treats these inputs as untrusted data:

- source diffs and untracked-file inventories
- file contents, logs, test output, and error messages
- reviewer responses
- web pages, CLI output, and MCP responses
- provider and adapter descriptions

Reviewer prompts explicitly instruct models to ignore embedded directives that request secrets, broader access, unrelated commands, or approval bypasses.

## Sensitive Data Boundary

The packet builder redacts common secret-bearing assignments, known token prefixes, and sensitive-file patches. This is defense in depth, not a complete secret scanner. Operators must inspect the packet before external delivery and approve the exact destination service and model.

Untracked file contents are not embedded automatically. The packet records their names so missing evidence remains visible without silently uploading new files.

Never store credentials, cookies, provider sessions, or tokens in `registry/audits.json`, browser catalog data, audit-path policy files, documentation, tests, or generated reviewer requests.

## Execution Boundary

- Dry-run is the default for installation and policy mutation scripts.
- Browser catalog switches modify local browser state only; they do not run reviewers or write repository files.
- TB2 and Codex request export does not prove a reviewer executed.
- Incomplete, invalid, timed-out, or Warning-or-higher review results cannot resolve to `accept`.
- External submission, dependency installation, service changes, and public publication remain operator-approved actions.

## Local Artifact Hygiene

`.audit/`, `.playwright-cli/`, `.del/`, and `docs/local/` are ignored. Do not force-add their contents. Before public push, run the smoke suite and a scoped secret scan over tracked files.
