# TB2 Orchestrator 契約

[English](tb2-orchestrator-contract.md)

本文件定義 External Audit Orchestrator 與 TB2 runtime 之間的穩定邊界。它是契約，不是 implementation plan；英文版為 authoritative source。

## Ownership Boundary

本 repository 負責：

- audit packet format
- 單一或三角色 TB2 request artifact export
- 預期 reviewer-result shape
- result wrapper validation
- normalized report merge
- live TB2 tools 不可用時的 fallback instructions

TB2 runtime 負責 workstream creation、reviewer process lifecycle、transport、waiting、transcript storage 與 runtime diagnostics。

## Supported States

- `tb2-template-export`：本 repository 支援，只產生 request artifacts。
- `tb2-live-review`：只有 active runtime 提供已審查的 TB2 execution tools 時才可使用。

Request artifact 絕不代表 reviewer 已經執行。

## Request Contract

每個 request 包含 stable IDs、reviewer profile、audit mode、scope、packet path/hash、transport mode、prompt、expected output schema、timeout、provenance policy 與 redaction policy。

支援角色：

- `product-process`
- `engineering-test`
- `compatibility-provenance`

預設 transport 是 `path-reference`。Embedded packet content 必須由 operator 明確 opt in，因為 packet 可能包含 diff 與 private project context。

## Reviewer Result Contract

Completed reviewer 必須回傳：

- `reviewer_id`
- `verdict`
- `findings`
- `assumptions`
- `reference_inputs_used`
- `confidence`
- `requires_rerun`

Runtime wrapper 可回報 `completed`、`timeout`、`invalid` 或 `failed`；非 completed wrapper 不得產生 acceptance。

Request manifest 是 expected reviewer-set contract。Normalization 會拒絕 empty result array、missing expected reviewer、duplicate reviewer ID、unexpected reviewer ID、malformed wrapper，以及不符合 canonical schema 的 result object。

## Normalization Rules

- Valid 且 clean 的 results 可產生 `accept`。
- Warning 以上 finding 或 rerun verdict 產生 `fix-and-rerun`。
- Timeout、invalid 或 failed reviewer 產生 `fix-and-rerun`，除非明確 escalate 或 archive。
- Provenance 或 safety uncertainty 可產生 `escalate-to-human`。
- `archive-only` 只保存 evidence，不批准 implementation。
- Reviewer 提供的字串會以 escaped single-line Markdown 呈現，不能偽造 report heading 或 structure。

## Extension Rule

Request fields、transport、reviewer roles、wrapper status 或 disposition semantics 若有變更，必須同步更新 exporter、normalizer、documentation 與 smoke tests。Provider-specific metadata 不得分叉 canonical reviewer-result contract。
