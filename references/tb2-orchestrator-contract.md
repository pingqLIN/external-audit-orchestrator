# TB2 Orchestrator Contract

[繁體中文](tb2-orchestrator-contract.zh-tw.md)

This reference defines the stable boundary between External Audit Orchestrator and a TB2 runtime. It is a contract, not an implementation plan.

## Ownership Boundary

This repository owns:

- audit packet format
- one-role or three-role TB2 request artifact export
- expected reviewer-result shape
- result wrapper validation
- normalized report merge
- fallback instructions when live TB2 tools are unavailable

The TB2 runtime owns workstream creation, reviewer process lifecycle, transport, waiting, transcript storage, and runtime diagnostics.

## Supported States

- `tb2-template-export`: supported here; produces request artifacts only.
- `tb2-live-review`: available only when the active runtime exposes reviewed TB2 execution tools.

Request artifacts are never evidence that a reviewer ran.

## Request Contract

Each request carries stable IDs, reviewer profile, audit mode, scope, packet path and hash, transport mode, prompt, expected output schema, timeout, provenance policy, and redaction policy.

Supported roles:

- `product-process`
- `engineering-test`
- `compatibility-provenance`

Default transport is `path-reference`. Embedded packet content requires explicit operator opt-in because packets may contain diffs and private project context.

## Reviewer Result Contract

Completed reviewers return:

- `reviewer_id`
- `verdict`
- `findings`
- `assumptions`
- `reference_inputs_used`
- `confidence`
- `requires_rerun`

Runtime wrappers may report `completed`, `timeout`, `invalid`, or `failed`. Non-completed wrappers never permit acceptance.

The request manifest is the expected reviewer-set contract. Normalization rejects empty result arrays, missing expected reviewers, duplicate reviewer IDs, unexpected reviewer IDs, malformed wrappers, and result objects that do not match the canonical schema.

## Normalization Rules

- Valid, clean results may resolve to `accept`.
- Warning-or-higher findings or rerun verdicts resolve to `fix-and-rerun`.
- Timeout, invalid, or failed reviewers resolve to `fix-and-rerun` unless explicitly escalated or archived.
- Provenance or safety uncertainty may resolve to `escalate-to-human`.
- `archive-only` records evidence without approving implementation.
- Reviewer-provided strings are rendered as escaped single-line Markdown content so they cannot forge report headings or structure.

## Extension Rule

Changes to request fields, transport, reviewer roles, wrapper status, or disposition semantics require matching exporter, normalizer, documentation, and smoke-test updates. Provider-specific metadata must not fork the canonical reviewer-result contract.
