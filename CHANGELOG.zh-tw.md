# Changelog

[English](CHANGELOG.md)

本文件記錄 project 的重要變更。

## 0.2.0 - 2026-07-17

### Added

- Canonical audit-path registry 與 JSON schema。
- 可搜尋的 static Audit Path Control Room，包含 provider/mode filters、route dossier、local switches、persistence 與 policy export。
- Dry-run-first catalog query、per-project path state 與 browser-data generation CLI。
- 英文與繁體中文 architecture、UI、security 與 detailed reference 文件。
- Windows GitHub Actions smoke validation。

### Changed

- 將 Codex output schema 統一為 canonical reviewer-result contract。
- Disposition 改為 evidence-driven：incomplete reviewer、reviewer rerun verdict、Warning 以上 finding 都不能被 override 成 `accept`。
- `WorkingTree` evidence 現在包含 staged、unstaged tracked diffs 與明確的 untracked-file inventory。
- 所有 reviewer paths 加入 prompt-injection boundary 與常見 secret-bearing-line redaction。
- Same-provider flow 可明確選擇 Claude 或 Codex。
- Claude reviewer installation 加入 collision guard；force replacement 必須明確指定且會保留 backup。
- Browser automation boundary guidance 改為 platform-neutral，並新增繁中 companion。
- Reviewer normalization 加入精確 manifest completeness、strict schema validation、duplicate rejection 與 Markdown-safe rendering。
- TB2 改用 structured JSON serialization，並把 path-scoped Git evidence 限制在指定路徑。
- 預設 packet/report artifact 改放在 fail-closed `.audit/` isolation；Codex exec 預設不持久化 local rollout file。
- Catalog CLI search/output 現在涵蓋 array metadata 與 operational gate fields，並修正 catalog dialog accessible name。
- 移除過時的 standalone TB2 placeholder template，改以 structured exporter contract 為準。
- Unified runner 現在會強制執行 local audit-path policy，支援 exact-route selection 與明確 disabled-route preparation override。
- 所有 executable documentation 明確以 PowerShell 7 為 supported runtime。
- 新增完整 registry-schema contract check 與 isolated artifact-boundary test。
- Web 與 Claude reviewer prompt 已對齊精確 canonical JSON result contract，documented attribution kind 也已統一。
- 新增 TB2 契約繁中 companion，Claude hook 改用 PowerShell 7。
- Web route 現在強制 exact provider selection；catalog JSON output 在零、一或多筆結果時都保持 array shape。
- Reviewer escalation precedence 高於 incomplete-result fallback，TB2 單檔 result 也會強制 manifest completeness。
- Blocking disposition 現在會決定自己的 Next Action，TB2 evidence adapter 也已按實際 orchestrator-input contract 說明。
- Custom output replacement 現在有 tracked/link rejection 與 backup-preserving `-ForceOverwrite` guard。
- 每個 web catalog entrypoint 都綁定 exact route ID，browser override 也會在 persistence/export 前清理。
- Windows tracked-destination detection 現在支援 case-aware 比較，legacy Markdown review 的 canonical provenance 也會保留。
- Codex/TB2 result 現在綁定 immutable per-run packet hash 與 request ID；normalization-only flow 不再重建 packet。
- Read-only Claude reviewer 已移除 Bash，並記錄 inherited parent-permission limitation。
- 新增 Authorization-scheme redaction、automated-mode provenance 必填、immutable path-confined run ID、精確 TB2 result path 與不受 route policy 阻擋的 normalization-only processing。
- 強化 Authorization assignment 遮罩、wrapper state 一致性、single-use atomic Codex result finalization 與 packet-creation guard ordering。
- 新增 atomic Codex pre-execution start marker，確保中斷的 run 仍維持 immutable 且可稽核。
- 修補含標點的 secret assignment、custom-output overwrite、preflight mutation ordering 與不相容 TB2 manifest acceptance 缺口。
- 移除 reviewer-controlled path 解參考、統一其餘 mutation guards、讓 explicit human escalation 優先於 archival verdict，並加入 multiline structured-secret redaction。
- 集中 normalization/exporter 的 trusted packet validation、拒絕 packet-leaf link、避免 TB2 path-reference body read，並遮罩完整 indentation-scoped secret block。
- 將 TB2 normalization 綁定 exported request manifest、涵蓋 YAML scalar modifier/comment、修正 relative single-reviewer output cohesion，並加入 prompt/schema integrity binding。

### Security

- Web、Claude、Codex、TB2 reviewer prompt 都加入 packet trust-boundary instructions。
- 新增 public artifact ignore rules 與 pre-publication guidance。
- 防止 unsafe manual disposition override 把失敗 review 轉成 acceptance。
- 防止 partial reviewer set、malformed JSON contract、reviewer Markdown injection 與 path-scope filename leakage 產生誤導報告。
- 收緊 token-prefix boundary，並從 redacted diff header 移除 sensitive tracked path。
- 強化 Git quoted 與 non-ASCII tracked、renamed、untracked sensitive filename 處理。
- 新增 PEM/OpenSSH private-key material redaction、fail-closed route-policy validation 與完全 self-hidden `.audit` sentinel。
- 集中 audit-artifact isolation 並驗證既有 ignore rule，且強化 sensitive-to-benign rename 的 whole-patch redaction。
- 任何 tracked 或會穿越 link 的 `.audit` destination 都會在寫入前被拒絕。
