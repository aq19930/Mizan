# Security baseline and review plan

**Review owner** Claude Code. Codex maintains server controls. Antigravity owns device enforcement. All tests use synthetic users and isolated stores. No live probing or secrets in tasks, screenshots, prompts or build logs.

| Area | Implemented or observed | Outstanding verification or remediation |
|---|---|---|
| Identity | Salted password hashing, JWT validation and password-version check | Review session revocation and concurrent rotation. AuthTickets currently uses process memory. |
| Configuration | Production rejects absent/default JWT signing key. Missing connection outside Testing fails startup. Jobs return 503 without configured secret. | Secret rotation and environment inventory. Never copy inherited fallback credentials. |
| Data access | Many handlers filter by user ID | Test linked transaction, account and commitment ownership with two isolated users. Derive balances on server. |
| Network | Public CORS policy and broad forwarded header trust remain | Restrict approved origins, proxy boundaries and tenant-aware throttling before release. |
| Device | Secure token storage and optional SMS review | Test isolation on account change, consent revocation, private lock screen and retention of rejected fingerprints. Release signing needs dedicated credentials. |
| AI | Message endpoint validates allowed cues | Confirm consent, retention, redaction and unavailable behavior for every provider. Guard chat content independently. |
| Operations | Job token required, basic DB readiness | Delivery stub can report success. Require confirmed provider receipts, redacted telemetry and restricted job access. |

## Handling policy

Never send OTPs, raw SMS, tokens, card or account numbers to AI. Keep provider secrets server-side. Allow keyword classification only with consent. Evaluate new aggregate fields for minimization before transmission. Preserve pending review locally. Retention duration and deletion rules need owner approval before public use.

## Release checks

- Confirm no secrets in tracked config, histories intended for sharing, build artifacts or logs. Rotate any exposed credential before reuse.
- Verify unauthorized requests, owner isolation, consumed tickets, reset failures, duplicate approvals and replay after recovery. Record sanitized expected and observed outcomes per environment.
- Verify transport, signing, dependency audit, restore drill and denied admin access. Assign unresolved P0 findings a blocking verdict.
- On suspected exposure suspend the affected integration, notify the owner through an approved channel, preserve redacted evidence and rotate affected keys. Retest before reopening.

See [review assignments](../CLAUDE.md) and [integration checks](INTEGRATION.md).
