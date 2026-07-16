# Audit Catalog UI

[繁體中文](AUDIT_CATALOG_UI.zh-tw.md)

## User Goal

The catalog is an operator control surface for answering three questions quickly:

1. Which audit paths exist?
2. Which provider, service, execution boundary, and maturity level does each path use?
3. Which paths are enabled for the current local policy?

Open `catalog/index.html` directly. The page has no package or network dependency.

## Information Architecture

- **Route finder** searches all descriptive fields and filters provider, mode, or enabled state.
- **Registered routes** presents a dense operational index instead of decorative cards.
- **Route dossier** opens detailed provider, service, path type, execution state, capabilities, documentation, and entrypoint information.
- **Local policy** records per-route switches in browser local storage and exports `audit-paths.json`.

The memorable interaction is a signal rail: every route has a lamp and a physical-style switch so availability remains legible in a dense list.

## Toggle Boundary

Switches intentionally do not execute commands or write repository files. They update local browser policy. Exported JSON can be placed at `.audit/config/audit-paths.json`, or the same state can be applied through `set-audit-path-state.ps1`.

This boundary keeps the static page usable from `file://` while preserving approval gates for filesystem changes and reviewer execution.

## Accessibility And Responsive Behavior

- Native search, select, checkbox, button, and dialog controls retain keyboard semantics.
- Every route switch has an audit-specific accessible label.
- Focus indicators use a high-contrast signal color.
- Reduced-motion preferences disable transitions.
- Desktop uses a dense route table; mobile changes composition into stacked route records rather than hiding essential provider or status information.

## Data Refresh

`registry/audits.json` is authoritative. Refresh the generated browser artifact after registry changes:

```powershell
.\scripts\export-audit-catalog-data.ps1 -Apply
```

Smoke validation checks that IDs and counts in `catalog/audits-data.js` match the registry.
