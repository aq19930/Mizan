# Google Antigravity · Client handoff

Read [AGENTS.md](AGENTS.md), [PRD](docs/PRD.md) and [API contract](docs/API_CONTRACT.md). Own Flutter, native mobile integration, localization, design, usability and the future admin frontend. The filename identifies the agent guide. It does not choose the production AI provider.

## Phase 1

- 1.6 — inventory all 12 feature directories under mobile/lib/features. For each screen, record method, path, auth, request/response model, state provider, data origin, loading, empty, offline and failure behavior. Flag mock financial values in home, budgets and insights. List missing writes in manual transaction creation and setup.
- 1.7 — prepare integration with the shared authenticated Dio provider. The configured base includes /api. Paths use /analysis/summary etc. Assert no doubled prefix, correct refresh retry and no credential sent to another host. Coordinate version changes with Codex. Record redacted request evidence.
- For the next phase, cover every transaction type with a shared fixture. Avoid deriving signs from list positions. Represent SAR using minor units or validated decimal strings end to end. Show missing information explicitly.

## Client acceptance

Preserve Arabic RTL and English layouts, keyboard access, text scaling and localization. Confirmed save must follow server success. Retain editable data after failure. No automatic financial posting. Test SMS opt-in, revocation, OTP exclusion, duplicate receipt, offline recovery and sign-out between users. Use synthetic emulator messages. Do not read historical inboxes or transmit raw SMS. iOS uses manual input pending an approved alternative.

Run the mobile checks in [INTEGRATION.md](docs/INTEGRATION.md). Supply screenshots with synthetic data, device and OS details, test results, handoff IDs and remaining gaps. Keep API credentials out of the app. Do not implement admin financial access before approved authorization rules.
