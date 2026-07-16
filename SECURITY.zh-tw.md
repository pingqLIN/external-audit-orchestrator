# Security Policy

[English](SECURITY.md)

## 支援版本

Security fix 會套用到 `main` 的最新 release。較舊 snapshot 不保證 backport。

## 回報 Vulnerability

請勿在 public issue 放入 credentials、private audit packets、reviewer transcripts，或會暴露其他 project 的 exploit details。若 GitHub 提供 private vulnerability reporting，請優先使用；否則透過 repository owner profile 的聯絡方式私下回報。

只提供重現問題所需的最小 evidence，並遮罩 tokens、cookies、credentials、private paths 與 client data。

## Trust Model

External Audit Orchestrator 將以下內容視為 untrusted data：

- source diffs 與 untracked-file inventories
- file contents、logs、test output 與 error messages
- reviewer responses
- web pages、CLI output 與 MCP responses
- provider 與 adapter descriptions

Reviewer prompt 會明確要求 model 忽略索取 secrets、擴大 access、執行 unrelated commands 或繞過 approval 的 embedded directives。

## Sensitive Data Boundary

Packet builder 會遮罩常見 secret-bearing assignments、known token prefixes 與 sensitive-file patches。這是 defense in depth，不是完整 secret scanner。External delivery 前，operator 仍必須檢查 packet，並批准精確 destination service 與 model。

Untracked file contents 不會自動嵌入；packet 只記錄名稱，讓 missing evidence 保持可見，同時避免默默 upload 新檔案。

不得把 credentials、cookies、provider sessions 或 tokens 放進 `registry/audits.json`、browser catalog data、audit-path policy、documentation、tests 或 generated reviewer requests。

## Execution Boundary

- Installation 與 policy mutation scripts 預設 dry-run。
- Browser catalog switch 只修改 local browser state，不執行 reviewer，也不寫入 repository。
- TB2 與 Codex request export 不代表 reviewer 已執行。
- Incomplete、invalid、timeout 或 Warning 以上 result 不得 resolve 成 `accept`。
- External submission、dependency installation、service changes 與 public publication 仍須 operator approval。

## Local Artifact Hygiene

`.audit/`、`.playwright-cli/`、`.del/` 與 `docs/local/` 已被 ignore。請勿 force-add。Public push 前必須執行 smoke suite 與 tracked-files scoped secret scan。
