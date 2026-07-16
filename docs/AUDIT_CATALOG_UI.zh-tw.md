# Audit Catalog UI

[English](AUDIT_CATALOG_UI.md)

## 使用者目標

Catalog 是 operator control surface，用來快速回答三個問題：

1. 目前有哪些 audit paths？
2. 每條 path 使用哪個 provider、service、execution boundary 與 maturity level？
3. Current local policy 啟用了哪些 path？

直接開啟 `catalog/index.html` 即可。頁面沒有 package 或 network dependency。

## 資訊架構

- **Route finder** 可搜尋所有描述欄位，並依 provider、mode、enabled state 篩選。
- **Registered routes** 使用高密度 operational index，而不是裝飾性的 cards。
- **Route dossier** 顯示 provider、service、path type、execution state、capabilities、documentation 與 entrypoint。
- **Local policy** 把 per-route switch 保存到 browser local storage，並可匯出 `audit-paths.json`。

主要記憶點是 signal rail：每條 route 都有狀態燈與實體感 switch，即使資訊密集仍能立即辨識可用狀態。

## Toggle Boundary

Switch 不會執行 command，也不會寫入 repository。它只更新 local browser policy。匯出的 JSON 可放到 `.audit/config/audit-paths.json`，或透過 `set-audit-path-state.ps1` 套用相同狀態。

這個邊界讓 static page 能從 `file://` 使用，同時保留 filesystem mutation 與 reviewer execution 的 approval gate。

## Accessibility 與 Responsive Behavior

- Native search、select、checkbox、button、dialog 保留 keyboard semantics。
- 每一個 route switch 都有 audit-specific accessible label。
- Focus indicator 使用高對比 signal color。
- Reduced-motion preference 會關閉 transition。
- Desktop 使用密集 route table；mobile 重新組合成 stacked route record，不隱藏必要 provider 或 status 資訊。

## Data Refresh

`registry/audits.json` 是 authoritative source。Registry 變更後執行：

```powershell
.\scripts\export-audit-catalog-data.ps1 -Apply
```

Smoke validation 會確認 `catalog/audits-data.js` 的 ID 與數量和 registry 一致。
