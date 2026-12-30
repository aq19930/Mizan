# Google Antigravity · Client handoff

Read [AGENTS.md](AGENTS.md), [PRD](docs/PRD.md) and [API contract](docs/API_CONTRACT.md). Own Flutter, native mobile integration, localization, design, usability and the future admin frontend. The filename identifies the agent guide. It does not choose the production AI provider.

## Phase 1

- 1.6 — inventory all 12 feature directories under mobile/lib/features. For each screen, record method, path, auth, request/response model, state provider, data origin, loading, empty, offline and failure behavior. Flag mock financial values in home, budgets and insights. List missing writes in manual transaction creation and setup.
- 1.7 — prepare integration with the shared authenticated Dio provider. The configured base includes /api. Paths use /analysis/summary etc. Assert no doubled prefix, correct refresh retry and no credential sent to another host. Coordinate version changes with Codex. Record redacted request evidence.
- For the next phase, cover every transaction type with a shared fixture. Avoid deriving signs from list positions. Represent SAR using minor units or validated decimal strings end to end. Show missing information explicitly.

## Client acceptance

Preserve Arabic RTL and English layouts, keyboard access, text scaling and localization. Confirmed save must follow server success. Retain editable data after failure. No automatic financial posting. Test SMS opt-in, revocation, OTP exclusion, duplicate receipt, offline recovery and sign-out between users. Use synthetic emulator messages. Do not read historical inboxes or transmit raw SMS. iOS uses manual input pending an approved alternative.

Run the mobile checks in [INTEGRATION.md](docs/INTEGRATION.md). Supply screenshots with synthetic data, device and OS details, test results, handoff IDs and remaining gaps. Keep API credentials out of the app. Do not implement admin financial access before approved authorization rules.

## Mandatory Notion documentation via MCP

Read and follow the full Notion protocol in [AGENTS.md](AGENTS.md) at session start and handoff. Use the installed Notion MCP plugin. Verify المسؤول is Antigravity on [1.6 inventory](https://app.notion.com/p/446b6c84cab0817bbd9df747a7833376) and [1.7 network integration](https://app.notion.com/p/446b6c84cab08181a2abd38c426c2f4d). Keep 1.7 blocked until 1.4 and 1.6 are accepted and its block is lifted.

Automatically log start, milestones, blockers and delivery separately in Arabic under سجل التنفيذ with your name and task ID. Include feature coverage, screen and API mapping, data origin, defects, tested SHA, UI/device evidence and test totals. Update الدليل and الحالة, then re-fetch and verify. Hold at بانتظار المراجعة on delivery. If disconnected, save pending notes in mobile/docs/ and report بانتظار المزامنة. Never expose tokens, raw SMS or customer data.
