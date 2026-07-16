# External Audit Orchestrator 詳細參考

[English](REFERENCE.md)

這是 version 0.2.0 的完整 operator 與 integrator reference。最短使用流程請先看 [README](../README.zh-TW.md)；需要精確 scope、mode、artifact、policy 或 extension behavior 時，使用本文件。

## 1. System Model

Workflow 分成六個獨立階段：

1. **Scope** 選擇 evidence surface。
2. **Packet** 收集 project evidence、checks、questions 與 reference inputs。
3. **Route** 準備一條 reviewer path。
4. **Review** 在 packet builder 之外產生 raw reviewer output。
5. **Normalize** 驗證 reviewer results 並決定 disposition。
6. **Policy** 控制 operator project 可使用哪些 registered paths。

匯出 packet 或 request 不代表 reviewer 已執行；啟用 path 也不會繞過 operator gate。

## 2. Scope Types

| Scope | Evidence | 重要限制 |
|---|---|---|
| `WorkingTree` | Staged、unstaged tracked diffs 與 untracked names | Untracked contents 不會自動嵌入 |
| `Staged` | 只有 index diff | Working-tree changes 被排除 |
| `CommitRange` | 指定 revision range 的 Git diff | Range 必須能在 target repo resolve |
| `Path` | 單一路徑的 tracked diff 與 untracked inventory | Reviewer 不得推論 path 外 evidence |
| `Manual` | Operator question，不自動產生 Git diff | Assumptions 與 missing evidence 必須明列 |

Packet 會遮罩常見 secret-bearing assignments、Bearer/Basic 等 Authorization scheme、known token prefixes、PEM/OpenSSH private-key block、長 key-like material 與 sensitive-file paths；這不能取代 operator inspection 或 dedicated secret scanner。

未指定 output path 時，packet 與 normalized report 會寫入 `.audit/packets/` 與 `.audit/reports/`。共用 isolation helper 會在缺少時建立 `.audit/.gitignore`；若既有 Git ignore rule 未涵蓋 sentinel 與 generated evidence，則 fail closed。Codex exec runner 使用 `--ephemeral` 防止 local rollout file persistence；provider-side processing 與 retention 仍由 provider policy 與 operator approval 管理。

所有 packet/report destination 都有 guard，包括 `.audit` 外的 custom path。Tracked file、directory 與 reparse-point path 會被拒絕。既有 untracked file 必須使用 `-ForceOverwrite`，且會先保留 timestamped sibling backup。

## 3. Audit Modes

### Same-provider subagent

`-SameProvider claude` 會 preview 或安裝 Claude reviewer bundle。Installation 預設 dry-run；若已存在不同 reviewer，apply 會停止。`-ForceOverwriteReviewer` 是明確 replacement gate，且會先保存 timestamped backup。

`-SameProvider codex` 只建立 packet 與 Codex parallel-reviewer instructions，不寫入 Claude files。

### External web

Flow 產生 packet 與 operator instructions。送出前必須確認精確 authenticated browser context、provider 與 model。保存 raw response 後再 normalize。

### External CLI 或 MCP

這是 adapter boundary；repo 不假設單一 universal CLI 或 MCP call。Audit evidence 必須記錄 exact tool、argument summary 與 raw result path。

### Codex exec

`codex-exec` 匯出 prompt、canonical JSON schema 與 local runner。Export 與 execution 是不同動作；generated runner 使用明確 sandbox，並把 reviewer 最後訊息寫入 local file。

Codex 與 TB2 預設匯出 immutable per-run directory。Completed wrapper 會綁定 `packet_path`、`packet_sha256`、`request_id` 與 `correlation_id`。Codex normalization 要求 operator 提供 `-ExpectedPacketPath`（或 unified-flow 的 `-PacketPath`），且路徑必須限制在 target project 的 `.audit` root；只有這個 trusted local path 會被解參考與計算 hash。Reviewer-controlled path 只作 inert string 比對。TB2 normalization 使用精確 manifest provenance，不解參考 reviewer path。Stale result 不能滿足較新的 run。Unified flow 收到 `-RawReviewPath` 時只做 normalization，不會靜默建立新 packet。

Automated `codex-exec` normalization 必須使用 bound wrapper；`tb2-template` 另外要求 valid request manifest。Run/correlation ID 必須 filename-safe、path-confined 且 single-use。Route enablement 只管 preparation，既有 evidence 永遠可做 read-only normalization。

### TB2 template

TB2 mode 匯出一個或三個 request files 與 manifest。Live execution 屬於 TB2 runtime，只有 reviewed runtime tools 可用時才能執行。詳見 [TB2 contract](../references/tb2-orchestrator-contract.zh-tw.md)。

`convert-tb2-execution-evidence.ps1` 會把 TB2 transport-evidence export 轉成 `orchestrator_evidence_input` document。它的下一個 consumer 是 packet preparation 或 operator analysis；它不是 canonical reviewer result，不得直接送進 report normalizer。

## 4. Canonical Reviewer Result

Structured reviewer 必須回傳：`reviewer_id`、`verdict`、`findings`、`assumptions`、`reference_inputs_used`、`confidence`、`requires_rerun`。

Finding severity 只能是 `Critical`、`Warning`、`Suggestion`；verdict 只能是 `accept`、`fix-and-rerun`、`escalate-to-human`、`archive-only`。

Disposition safety precedence：

- non-completed reviewer → 不得 accept
- reviewer rerun verdict 或 Warning 以上 finding → `fix-and-rerun`
- reviewer escalation → `escalate-to-human`
- completed clean results → `accept`
- operator `archive-only` → 保存 evidence，不批准 implementation

明確指定 `-Disposition accept` 也不能覆蓋 failed 或 material reviewer evidence。

Caller-supplied `-NextAction` 只有 final disposition 為 `accept` 時才會採用。Blocking、escalation 與 archive outcome 一律使用 disposition-derived action，避免操作指令與 safety result 矛盾。

## 5. Audit Path Registry

`registry/audits.json` 是 canonical catalog。每個 entry 包含 stable ID、display name、mode、path type、provider、service、description、docs、maturity、execution state、default enabled state、operator gate、entrypoint、capabilities 與 tags。

Schema 位於 `registry/audit-catalog.schema.json`。ID 是 stable policy key；變更 ID 必須 migration local overrides。

Registry 變更後執行：

```powershell
.\scripts\export-audit-catalog-data.ps1 -Apply
```

Smoke 會逐欄比較 generated browser data 與 canonical registry。

## 6. Path Discovery 與 Local Policy

Text search 涵蓋 scalar metadata、capabilities、tags、maturity 與 execution state；回傳 object 也保留 operational gate fields：

```powershell
.\scripts\get-audit-catalog.ps1 -Search "OpenAI"
.\scripts\get-audit-catalog.ps1 -Provider Anthropic -EnabledOnly
.\scripts\get-audit-catalog.ps1 -Mode external-web -AsJson
```

Preview local override：

```powershell
.\scripts\set-audit-path-state.ps1 `
  -TargetProject "C:\path\to\target-project" `
  -AuditId tb2-template `
  -State enabled
```

加入 `-Apply` 才會寫入 `.audit/config/audit-paths.json`。使用 `-State default` 移除 override 並恢復 registry default。

Policy loading 採 fail-closed：計算 effective state 前會驗證 version、top-level fields、audit IDs 與 `enabled`/`disabled` value。Malformed policy 不會回退成 registry default。

`run-external-audit-flow.ps1` 會在建立 packet 前強制執行 effective state。若 selected route disabled，preparation 會停止。`-AllowDisabledAuditPath` 是明確且會被記錄的 preparation override，不授權 reviewer execution 或 external delivery。External web mode 必須提供 `-AuditId`，因為 provider policy 必須精確。

[Audit Path Control Room](../catalog/index.html) 提供相同 discovery model。Browser switch 保存於 local storage 並可匯出 compatible policy JSON；頁面不執行 reviewer，也不修改 repository。

Browser override state 在 local persistence 或 export 前，會依目前 registry ID 與 `enabled`/`disabled` enum 清理，不會輸出 stale 或 malformed entry。

## 7. Command Reference

| Script | Mutation boundary | Output |
|---|---|---|
| `build-audit-packet.ps1` | 寫入指定 packet path | Markdown audit packet |
| `run-external-audit-flow.ps1` | Preparation 階段建立 packet；使用 `-RawReviewPath` 的 normalization-only processing 會跳過 packet creation | Flow summary 與 artifacts |
| `normalize-audit-report.ps1` | 寫入 normalized report | Markdown audit report |
| `export-claude-reviewer-bundle.ps1` | 沒有 `-Apply` 就是 dry-run | Reviewer asset 與 merged settings |
| `export-codex-exec-request.ps1` | 沒有 `-Apply` 就是 dry-run | Prompt、schema、runner |
| `export-tb2-audit-request.ps1` | 沒有 `-Apply` 就是 dry-run | Request JSON 與 manifest |
| `convert-tb2-execution-evidence.ps1` | 有 output path 才寫入 | Orchestrator evidence-input document |
| `ensure-safe-output-destination.ps1` | Guard helper；可不建立 artifact | Destination validation 與 optional backup |
| `ensure-audit-artifact-isolation.ps1` | Guard helper；缺少時才建立 sentinel | Fail-closed `.audit` isolation validation |
| `get-trusted-audit-packet.ps1` | Read-only guard；拒絕 UNC、URI、cross-root、ancestor-link 與 leaf-link packet | Canonical packet path、SHA-256 與 optional content |
| `get-audit-catalog.ps1` | Read-only | Objects 或 JSON |
| `set-audit-path-state.ps1` | 沒有 `-Apply` 就是 dry-run | Local policy JSON |
| `export-audit-catalog-data.ps1` | 沒有 `-Apply` 就是 dry-run | Generated browser data |

每個 generated Codex run directory 都是 single-use。Runner 在呼叫 Codex 前會原子建立 `started.json`；任何既有 start、final 或 partial evidence 都會阻擋再次執行。Result artifacts 先寫入同一 directory 的 temporary files，最後才移入 `completed.json` 作為 completion marker。失敗或部分完成的 run directory 應保留供診斷，請 export 新的 run ID，不要重跑原目錄。

Export 也會綁定 `prompt.md` 與 `audit-report.schema.json` 的 SHA-256。Runner 在寫入 `started.json` 前驗證兩個 inputs，因此 export 後被修改的 prompt 或 schema 不能沿用原 packet provenance。

Single-use protection 同時適用 default 與 custom Codex/TB2 output locations。既有 owned prompt、schema、runner、request、manifest 或 result marker 都不會被取代。TB2 normalization 只接受精確的 `external-audit-orchestrator.tb2.request-manifest.v1` contract；缺少、未知或多餘的 manifest field 都會被拒絕。

Audit artifact isolation 採 preflight-first：在建立 `.audit` 或 sentinel 前，先檢查 destination confinement、reparse point、Git ownership 與既有 ignore coverage。若 tracked sentinel 已從 worktree 刪除，會視為 user-owned deletion，絕不自動重建。Claude bundle、local state、catalog export、report、packet、Codex 與 TB2 mutation surfaces 共用相同的 link/collision preflight model；custom existing file 必須經過會保留 backup 的 force gate。

Normalizer 與兩個 direct request exporters 共用同一個 trusted-packet validator。Packet 必須是 target project `.audit` root 下的 regular non-link file；TB2 path-reference export 只對 validated file 計算 hash，不讀取 body。

TB2 normalization 只接受 `.audit/tb2/runs/<correlation-id>/requests/manifest.json` 的 exported regular non-link manifest。放在 results 的 manifest 屬 untrusted 並會被忽略。Project、mode、path correlation、request records、trusted packet path 與重新計算的 packet hash 必須全部吻合。Filename-only relative single-reviewer output 會以目前 PowerShell location 解析，讓 request 與 manifest 保持在同一 directory。

## 8. Source Attribution

Reference entry command-line shape：

```text
kind|target|reason
```

```powershell
-Reference "local-project|C:\path\to\reference-project|compared the adapter boundary"
-Reference "official-doc|https://example.com/reference|confirmed the provider execution contract"
```

只列出實際使用的 sources。Local cross-project reference 必須有 exact path 與 reason；web reference 必須有 direct URL 與 reason。

## 9. Security 與 Privacy Checklist

External delivery 或 public push 前：

1. 檢查 packet redaction summary。
2. 對 tracked files 執行 scoped secret scan。
3. 確認 untracked files 是刻意排除或已明確提供。
4. 確認精確 external service 與 model。
5. 保持 `.audit/` 與 browser automation artifacts untracked。
6. 不得把 request artifact 當成 reviewer execution evidence。
7. 在 report 保留 timeout、invalid、failed reviewer state。

正規化會強制執行 canonical reviewer-result schema；有 TB2 manifest 時，也會核對精確的預期 reviewer set。空陣列、缺漏、重複、額外或格式錯誤的 reviewer result 都不能產生 `accept`。Reviewer 提供的字串在輸出 Markdown 前會先轉義並壓成單行；path-scoped packet 的 status、diff 與 untracked-file inventory 也只限指定路徑。

Legacy Markdown 仍是 compatibility input。其 `Reference Inputs Used` bullet 必須使用 `- kind: target - reason`；有效 entry 會轉成 canonical reference object，malformed provenance 會使 reviewer result invalid，而不是被靜默丟棄。

詳見 [SECURITY.md](../SECURITY.zh-tw.md)。

## 10. Validation 與 Release

```powershell
.\validation\run-smoke.ps1
```

Suite 涵蓋 PowerShell parsing、registry/browser synchronization、packet evidence/redaction、path-scope privacy、JSON-safe TB2 export、reviewer-set completeness、strict schema rejection、Markdown injection containment、Claude collision、Codex schema normalization、disposition precedence 與所有 unified mode branches。

Publication 前還要執行 `git diff --check`、local Markdown link validation、tracked secret/private-planning scan、remote/visibility confirmation，以及 push 後 remote commit verification。

## 11. 新增 Route

1. 加入 unique registry entry。
2. 重用 existing mode 或新增 isolated adapter。
3. 保持 canonical reviewer-result contract。
4. 記錄 provider、service、maturity、execution、gate 與 attribution boundaries。
5. 重新產生 browser data。
6. 加入 query、routing、negative-path 與 normalization coverage。
7. Experimental 或 unvalidated path 預設 disabled。
8. 通過 smoke 與 read-only reviewer 後才接受。

Ownership 與 rollback model 詳見 [可擴充 Audit Path 架構](AUDIT_PATH_ARCHITECTURE.zh-tw.md)。

## 12. Troubleshooting

- **Packet 缺少 untracked content：** stage file 或提供 explicitly approved artifact；names-only 是刻意的安全邊界。
- **Claude reviewer collision：** 先檢查既有檔案；只有確定 replacement 與 backup 時才使用 force gate。
- **有 Codex request 但沒有 report：** 另外執行 generated reviewer、保存 JSON，再 normalize。
- **有 TB2 request 但沒有 reviewer status：** live runtime execution 尚未發生。
- **Catalog page 過期：** 重新產生 `catalog/audits-data.js` 並跑 smoke。
- **Unsafe accept 被拒絕：** 檢查 reviewer status、verdict、rerun flag 與 Warning 以上 findings。
