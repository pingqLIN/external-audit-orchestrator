# Mode：External Web Audit

[English](mode-web-manual.md)

當使用者希望透過 ChatGPT、Claude、Gemini 等 browser product，進行可見且由人監督的 review 時，使用此模式。

當 automation boundary 不明確時，這是最安全的 fallback。

## 使用理由

- 避免 hidden automation
- 容易確認實際送出的內容
- 適用於沒有穩定 CLI 或 MCP path 的 provider

## Procedure

1. 建立 audit packet。
2. 手動把 packet 貼入 web UI。
3. 要求 read-only findings。
4. 將 response 保存回 project note 或 audit report。
5. 將 findings normalize 成標準 report format。

## Automation Boundary Checks

當 operator 要求 agent 把 packet 送進 browser product 時，送出前必須驗證 execution path：

1. 確認 automation tool 能控制登入 target provider 的精確 browser context。
2. 在輸入或送出 packet 前，確認 requested model 或 mode 可選。
3. Disabled model selector、login wall、CAPTCHA、MFA prompt 或 browser safety prompt 都是 blocker。
4. 只看見 browser window 不代表可執行；active tool 必須能控制該 authenticated context。
5. Authentication error 或缺少 profile credentials 是 tooling blocker，不代表 target 不需要登入。
6. 使用具名 browser-automation skill 或 adapter 前，先確認其 runtime tools 實際可用。
7. 不得為了繼續進度，把 packet 送到 fallback model、temporary unauthenticated profile 或 default free model。
8. 成功送出後，先把 raw response 存到本機，再執行 normalization。

## Required Safeguards

- 不得宣稱 web reviewer 看過實際未收到的 local files。
- 除非使用者明確批准 upload，否則不得包含 sensitive content。
- 在 `Audit Mode` 或 `Assumptions` 記錄 service name。

## Recommended Prompt Entry

以 [../assets/web/external-audit-request.md](../assets/web/external-audit-request.md) 作為 packet wrapper 起點。

## Attribution Note

若 web review guidance 或 decision criteria 來自 official docs 或 public skills，必須在 final report 重複列出相關 references。
