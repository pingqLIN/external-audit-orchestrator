# 可擴充 Audit Path 架構

[English](AUDIT_PATH_ARCHITECTURE.md)

## 目的

External Audit Orchestrator 將 audit discovery、execution routing、reviewer result 與 operator policy 分離。加入新的服務商或傳輸路徑時，不需要分叉 normalized report contract，也不必在每個 consumer 裡持續加入硬編碼分支。

## 架構

```mermaid
flowchart LR
    R[registry/audits.json] --> Q[get-audit-catalog.ps1]
    R --> G[export-audit-catalog-data.ps1]
    R --> V[validation/run-smoke.ps1]
    S[.audit/config/audit-paths.json] --> Q
    S --> C[Operator policy]
    G --> U[catalog/index.html]
    U --> E[匯出的 audit-paths.json]
    P[Audit packet] --> A[Path adapter]
    A --> O[Canonical reviewer result]
    O --> N[normalize-audit-report.ps1]
```

各邊界彼此獨立：

1. **Registry** 描述 audit path 的身分與能力。
2. **Local policy** 決定單一 operator project 是否啟用該 path。
3. **Path adapter** 準備或執行 provider-specific route。
4. **Canonical reviewer result** 與 provider 無關。
5. **Normalizer** 決定 disposition，且不允許不安全的 accept override。
6. **Catalog UI** 提供路徑探索與 local policy 匯出，不執行 reviewer。

## Canonical Registry Contract

`registry/audits.json` 是 authoritative source；`registry/audit-catalog.schema.json` 定義每一條 route：

- 身分：`id`、`name`
- 路由：`mode`、`path_type`、`entrypoint`
- 服務商資訊：`provider`、`service`
- 操作說明：`description`、`docs`
- 成熟度：`maturity`、`execution_state`
- policy 預設：`default_enabled`、`requires_operator_gate`
- discovery metadata：`capabilities`、`tags`

ID 是穩定的 kebab-case key。變更 ID 等同 policy migration，因為 local override 會引用它。

## 新增 Audit Path

1. 加入一個具有全域唯一 ID 的 registry entry。
2. 新增或重用 mode adapter，將 provider-specific 行為限制在 adapter 邊界。
3. Adapter 必須回傳或保留 canonical reviewer-result 欄位：`reviewer_id`、`verdict`、`findings`、`assumptions`、`reference_inputs_used`、`confidence`、`requires_rerun`。
4. 補上 provider 文件與來源標註。
5. 重新產生 browser data：

   ```powershell
   .\scripts\export-audit-catalog-data.ps1 -Apply
   ```

6. 為 registry validity、routing behavior 與 result normalization 增加 smoke coverage。
7. Experimental 或 template-only path 在真實 runtime evidence 足夠前，預設保持 disabled。

## Policy 與開關語義

Registry default 是 package policy；per-project override 位於：

```text
.audit/config/audit-paths.json
```

這是 local operational state，預設不應 commit。值可為 `enabled` 或 `disabled`；移除 override 就會恢復 registry default。

```powershell
.\scripts\set-audit-path-state.ps1 `
  -TargetProject "C:\path\to\target-project" `
  -AuditId tb2-template `
  -State enabled `
  -Apply
```

Enabled 代表該 path 可被探索與準備。Unified runner 會在建立 packet 或 provider artifact 前讀取 `.audit/config/audit-paths.json`；若選定 mode 的所有 matching path 都 disabled，就會停止。`-AllowDisabledAuditPath` 是明確的 preparation-only override，並會記錄在 flow summary。兩種狀態都不會繞過 operator gate、credentials、external upload approval 或 live reviewer execution boundary。

## Extension Invariants

- Registry 不儲存 credentials 或 provider session state。
- Browser toggle 不會執行 audit。
- 匯出的 request artifact 不等於 reviewer evidence。
- Warning 以上 finding 與 incomplete reviewer 不得被 override 成 `accept`。
- External delivery 必須先檢查 packet，並確認精確 provider 與 model。
- Provider adapter 可以增加 metadata，但不可分叉 canonical reviewer-result contract。

## Rollback

- 移除新的 registry entry，並重新產生 `catalog/audits-data.js`。
- 只有在沒有 entry 引用 adapter 後才能移除 adapter。
- 從 local `overrides` 移除對應 key 即可恢復 default policy。
- Reviewer-result contract 與 registry entry 分離，因此既有 normalized report 仍然有效。
