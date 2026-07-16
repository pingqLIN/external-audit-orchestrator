# Mode: External Web Audit

[繁體中文](mode-web-manual.zh-tw.md)

Use this mode when the user wants visible, human-supervised review through a browser product such as ChatGPT or Gemini.

This is the safest fallback when automation boundaries are unclear.

## Why this mode

- avoids hidden automation
- easy to inspect exactly what was sent
- compatible with providers that do not expose stable CLI or MCP paths

## Procedure

1. build the audit packet
2. paste the packet into the web UI manually
3. ask for read-only findings only
4. copy the response back into the project note or audit report
5. normalize the findings into the standard report format

## Automation boundary checks

When the operator asks an agent to paste packets into Gemini, Claude, ChatGPT, or another browser product, verify the execution path before sending any packet:

1. Confirm the automation tool can control the exact browser context that is logged in to the target provider.
2. Confirm the requested model or mode is selectable before typing or submitting the packet.
3. Treat a disabled model selector, login wall, CAPTCHA, MFA prompt, or browser safety prompt as a blocker.
4. Treat a visible browser window as insufficient by itself; the active tool must control the exact authenticated context.
5. Treat authentication errors or missing profile credentials as tooling blockers, not as evidence that no login is required.
6. Before using a named browser-automation skill or adapter, verify that its required runtime tools are actually available.
7. Do not send the packet to a fallback model, temporary unauthenticated browser profile, or default free model just to make progress.
8. After a successful submission, save the raw response locally before normalization.

## Required safeguards

- do not claim the web reviewer saw local files it did not actually receive
- keep sensitive content out unless the user explicitly approves the upload
- record the service name in `Audit Mode` or `Assumptions`

## Recommended prompt entry

Use [../assets/web/external-audit-request.md](../assets/web/external-audit-request.md) as the starting packet wrapper.

## Attribution note

If the web review guidance or decision criteria came from official docs or public skills, repeat those references in the final report.
