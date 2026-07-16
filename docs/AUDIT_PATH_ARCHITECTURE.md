# Extensible Audit Path Architecture

[繁體中文](AUDIT_PATH_ARCHITECTURE.zh-tw.md)

## Purpose

External Audit Orchestrator separates audit discovery, execution routing, reviewer results, and operator policy. A new provider or transport can be added without changing the normalized report contract or hard-coding another branch into every consumer.

## Architecture

```mermaid
flowchart LR
    R[registry/audits.json] --> Q[get-audit-catalog.ps1]
    R --> G[export-audit-catalog-data.ps1]
    R --> V[validation/run-smoke.ps1]
    S[.audit/config/audit-paths.json] --> Q
    S --> C[Operator policy]
    G --> U[catalog/index.html]
    U --> E[Exported audit-paths.json]
    P[Audit packet] --> A[Path adapter]
    A --> O[Canonical reviewer result]
    O --> N[normalize-audit-report.ps1]
```

The boundaries are intentionally independent:

1. **Registry** describes what an audit path is.
2. **Local policy** says whether that path is enabled for one operator project.
3. **Path adapter** prepares or invokes the provider-specific route.
4. **Canonical reviewer result** is provider-neutral.
5. **Normalizer** decides disposition without allowing unsafe acceptance overrides.
6. **Catalog UI** discovers paths and exports local policy; it never executes reviewers.

## Canonical Registry Contract

`registry/audits.json` is authoritative. `registry/audit-catalog.schema.json` defines each route:

- identity: `id`, `name`
- routing: `mode`, `path_type`, `entrypoint`
- provider context: `provider`, `service`
- operator explanation: `description`, `docs`
- lifecycle: `maturity`, `execution_state`
- policy defaults: `default_enabled`, `requires_operator_gate`
- discovery metadata: `capabilities`, `tags`

IDs are stable kebab-case keys. Changing an ID is a policy migration because local overrides use it.

## Adding A New Audit Path

1. Add one registry entry with a globally unique ID.
2. Add or reuse a mode adapter. Keep provider-specific behavior behind that adapter.
3. Make the adapter return or preserve the canonical reviewer-result fields:
   `reviewer_id`, `verdict`, `findings`, `assumptions`, `reference_inputs_used`, `confidence`, and `requires_rerun`.
4. Add the provider documentation and attribution source.
5. Refresh browser data with:

   ```powershell
   .\scripts\export-audit-catalog-data.ps1 -Apply
   ```

6. Extend smoke coverage for registry validity, routing behavior, and result normalization.
7. Keep experimental or template-only paths disabled by default until real-runtime evidence supports promotion.

## Policy And Toggle Semantics

Registry defaults are package policy. Per-project overrides live at:

```text
.audit/config/audit-paths.json
```

The file is local operational state and should not be committed by default. Values are `enabled` or `disabled`; removing an override restores the registry default.

```powershell
.\scripts\set-audit-path-state.ps1 `
  -TargetProject "C:\path\to\target-project" `
  -AuditId tb2-template `
  -State enabled `
  -Apply
```

An enabled path is discoverable and permitted for preparation. The unified runner loads `.audit/config/audit-paths.json` before creating a packet or provider artifact and blocks a selected route when every matching path is disabled. `-AllowDisabledAuditPath` is the explicit preparation-only override and is reported in the flow summary. Neither state bypasses operator gates, credentials, external-upload approval, or live reviewer execution boundaries.

## Extension Invariants

- Registry data never contains credentials or provider session state.
- Browser toggles never execute an audit.
- Exported request artifacts are not reviewer evidence.
- Warning-or-higher findings and incomplete reviewers cannot be overridden to `accept`.
- External delivery requires packet inspection plus exact provider and model approval.
- Provider adapters may add metadata, but must not fork the canonical reviewer-result contract.

## Rollback

- Remove a new registry entry and regenerate `catalog/audits-data.js`.
- Remove its adapter only after no registry entry references it.
- Delete the corresponding key from local `overrides` to restore default policy.
- Existing normalized reports remain valid because the reviewer-result contract is independent of registry entries.
