# External Audit Orchestrator

[English](README.md)

> 可重複執行的外部審查封包、reviewer 路由、來源標註與標準化 findings，適合開發期間的 review gate。

External Audit Orchestrator 將臨時性的「請幫我 review」交接，整理成穩定的 skill workflow。它會從真實專案證據建立 audit packet，依照單一支援模式交給 reviewer，並把 reviewer output 正規化成一致的 audit report。這個 package 採 local-first 設計，重視明確 provenance，且除非使用者要求 auto-fix，review 預設維持 read-only。

## Features

- **Audit packet builder** - 擷取 scope、project context、git evidence、checks、questions 與 reference inputs
- **Mode-specific routing** - 支援 `same-provider-subagent`、`external-web`、`external-cli-mcp`、`codex-exec`、`tb2-template`
- **TB2 template export** - 輸出可交給未來 TB2 reviewer 的 request artifacts，但不宣稱 live execution 已完成
- **Claude reviewer bundle** - 匯出 read-only reviewer subagent template 與 optional settings hook
- **Report normalizer** - 將 JSON-first 或 legacy Markdown reviewer output 轉成統一 report shape
- **Source attribution guardrail** - 要求所有外部參考都列出 local path、URL 與使用理由
- **Audit path registry** - 在單一 canonical catalog 管理 provider、service、maturity、execution boundary 與 extension metadata
- **Operator control room** - 搜尋 audit routes、開啟詳細 dossier、切換 local policy，並在不執行 reviewer 的前提下匯出 state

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

這個 repository 是此 skill 的 standalone source package：

Clone 或 copy 到任意 local path，例如：

```text
C:\path\to\external-audit-orchestrator
```

安裝或投影後的 consumer copy 可能位於：

```text
runtime/skills/external-audit-orchestrator
```

若要 release package，請依照 [references/release-checklist.md](references/release-checklist.md)。

## Quick Start

### PowerShell 7

本專案需要 PowerShell 7（`pwsh`），不支援 Windows PowerShell 5.1 runtime。

```powershell
# 1. 指定已安裝 skill 與要審查的專案。
$skillRoot = "C:\path\to\external-audit-orchestrator"
$targetProject = "C:\path\to\your-project"

# 2. 建立 working-tree audit packet，並準備預設 same-provider flow。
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

把產出的 packet 貼到指定 web reviewer，將 raw reviewer response 存成本機檔案，再用 `-RawReviewPath` 重新執行 flow 以產生標準化 report。

External web mode 必須指定精確 `-AuditId`，確保 packet preparation 前會強制執行該 provider 的 enabled/disabled policy。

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

TB2 在真實 runtime evidence 足夠前預設 disabled。範例使用明確的 preparation-only override；也可以先用 `set-audit-path-state.ps1` 啟用 `tb2-template`。輸出的 request JSON 不代表 reviewer 已執行。

## Command Reference

| Script | Description |
|---|---|
| `scripts/run-external-audit-flow.ps1` | 統一入口：建立 packet、執行 mode-specific export，並可選擇正規化 report |
| `scripts/build-audit-packet.ps1` | 從 target project evidence 建立 Markdown audit packet |
| `scripts/normalize-audit-report.ps1` | 將 raw reviewer output 轉成標準 audit report format |
| `scripts/export-tb2-audit-request.ps1` | 匯出 TB2 reviewer request JSON 與 manifest artifacts |
| `scripts/export-claude-reviewer-bundle.ps1` | 匯出 Claude read-only reviewer template 與 settings snippet |
| `scripts/get-audit-catalog.ps1` | 搜尋 canonical audit path registry，並可套用 local policy |
| `scripts/set-audit-path-state.ps1` | Dry-run-first 的 per-project audit path enable/disable override |
| `scripts/export-audit-catalog-data.ps1` | 從 canonical registry 更新 static catalog page data |

## Modes

| Mode | Best For | Output |
|---|---|---|
| `same-provider-subagent` | 預設 review path - local subagent 或 parallel reviewer flow | Audit packet；有 raw output 時可產生 normalized report |
| `external-web` | 透過 browser product 進行可見、人工監督的 review | Audit packet 與 operator instructions；保存 raw output 後產生 report |
| `external-cli-mcp` | 穩定 CLI 或 MCP reviewer toolchain | Audit packet 與 operator instructions；保存 stdout/transcript 後產生 report |
| `codex-exec` | 產生 scripted Codex reviewer request | Codex exec request artifacts；只有執行產出的 runner 才代表 reviewer execution |
| `tb2-template` | 可追蹤的未來 TB2 reviewer handoff | TB2 request JSON 與 manifest；不宣稱 live review |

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

1. 決定 scope：`WorkingTree`、`Staged`、`CommitRange`、`Path` 或 `Manual`。
2. 用真實 evidence 與具體 reviewer questions 建立 audit packet。
3. 除非使用者要求多 reviewer 視角，否則只選一種 mode。
4. 除非明確要求 auto-fix，reviewer 維持 read-only。
5. 將 raw reviewer output 正規化成標準 report shape。
6. 決定 `accept`、`fix-and-rerun`、`escalate-to-human` 或 `archive-only`。

## Tutorial

完整教學請見 [docs/USAGE.zh-TW.md](docs/USAGE.zh-TW.md)。

精確 contracts、command boundaries、security checks、extension steps 與 troubleshooting 請見 [詳細參考](docs/REFERENCE.zh-tw.md)。

## 文件導覽

- [使用教學](docs/USAGE.zh-TW.md) - task-oriented walkthrough
- [詳細參考](docs/REFERENCE.zh-tw.md) - scopes、modes、contracts、commands、policy 與 troubleshooting
- [Audit path 架構](docs/AUDIT_PATH_ARCHITECTURE.zh-tw.md) - ownership 與 extension boundaries
- [Catalog UI](docs/AUDIT_CATALOG_UI.zh-tw.md) - search、detail、toggle 與 accessibility design
- [TB2 契約](references/tb2-orchestrator-contract.zh-tw.md) - request、reviewer-set 與 normalization boundaries
- [Security policy](SECURITY.zh-tw.md) - trust model、reporting 與 sensitive-data boundary
- [Changelog](CHANGELOG.zh-tw.md) - release history

## Audit Path Catalog

直接開啟 [catalog/index.html](catalog/index.html)，即可檢視 audit types、providers、services、execution boundaries、maturity、capabilities 與 effective enabled state。頁面只在 local browser 保存 switch 並匯出 policy JSON，不會執行 reviewer。

架構詳見 [可擴充 Audit Path 架構](docs/AUDIT_PATH_ARCHITECTURE.zh-tw.md) 與 [Audit Catalog UI](docs/AUDIT_CATALOG_UI.zh-tw.md)。

## Testing

從此 repository root 執行 validation：

```powershell
.\validation\run-smoke.ps1
```

smoke test 會涵蓋 parser checks、audit packet generation、report normalization、TB2 request export、Claude bundle dry-run behavior 與 unified flow runner output。

## AI-Assisted Development

This project was developed with AI assistance.

| Model | Role |
|---|---|
| OpenAI Codex | Documentation authoring, repository inspection, and README structure alignment |

> Warning: While the author has made every effort to review and validate the AI-generated code and documentation, no guarantee can be made regarding its correctness, security, or fitness for any particular purpose. Use at your own risk.

## License

[MIT](LICENSE)
