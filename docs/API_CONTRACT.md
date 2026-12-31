# HTTP contract · Phase 1

**Runtime baseline** 66 existing operations preserved plus GET /health/ready. The inventory below describes registered paths. Endpoint presence does not certify financial correctness. DTO source is [Mizan.Contracts](../src/Mizan.Contracts/). JSON uses camelCase. Send application/json over HTTPS. Configure /api exactly once. The current mobile base already contains /api.

## Existing integration

- Register or log in with email and password, plus fullName on registration. AuthResponse returns accessToken, refreshToken, expiresIn in seconds, userId, email and fullName. Supply Authorization bearer credentials on protected calls. Refresh once and replace both tokens. A repeated refresh ticket returns 401. Logout consumes a refresh ticket.
- Forgot-password accepts email. Recovery uses code and password. SMTP unavailable can yield 503. Authentication throttling can yield 429. Handle 400, 401, 403, 404, 409 and 5xx explicitly. Legacy errors vary between text and JSON.
- POST /api/messages/classify accepts a JSON array of 1–24 allowed keyword tokens, for example ["bill","due"]. Response 200 contains kind, 204 means local review, 400 invalid cues, 403 analysis disabled. No raw message, sender, amount, account or OTP goes to classification.
- POST /api/transactions/detected follows explicit approval. For an unpaid invoice use POST /api/commitments with isRecurring=false, autoRenew=false, frequency=OneTime and a confirmed dueDate. Multiple amounts require review. Sequential duplicate checks do not guarantee concurrency safety.
- GET /health/ready returns 200 when the wallet and transaction tables are readable and 503 on query failure. Internal jobs use X-Internal-Token and return 503 if unconfigured. Never supply job credentials to clients.

## Version 1 design for review

The /api/v1 prefix is approved. These candidate fields are **not live**. Keep legacy consumers on /api until contract tests, client migration and rollback are verified. Do not alias inconsistent legacy semantics.

Example proposed POST /api/v1/transactions using synthetic data

~~~json
{"walletId":"00000000-0000-4000-8000-000000000001","type":"TRANSFER_OUT","amountMinor":20000,"feeMinor":500,"currency":"SAR","occurredAt":"2026-01-15T08:00:00Z"}
~~~

Require an Idempotency-Key per approved intent and scope it to owner and operation. Server derives direction and totals. Return 201 with id, direction OUT, debitMinor 20500 and creditMinor 0. A replay returns the recorded result. A reused key with different input returns 409. Reject unknown types, precision loss, negative fees, non-owned references and unsupported currency. Responses should use a stable error code, field errors and traceId without sensitive data.

| Legacy integer | Meaning | Target direction |
|---|---|---|
| 1, 8, 10, 11 | Transfer in, refund, salary, deposit | IN |
| 0, 2, 3, 4, 5, 6, 7 | Purchase, transfer out, local transfer, bill, POS, online purchase, ATM | OUT for existing single-leg records |
| 9, 12, 13, 14 | Fee, fine, government payment, subscription | OUT |
| 15, 16 | Adjustment, unknown | Separate audited workflow or reject |

Legacy responses may default direction to OUT. Correct server mapping and typed Flutter fixtures together before switching readers.

## Registered operations

Public means no JWT required. Auth routes validate credentials, tickets or codes as appropriate. Job routes require a separate secret.

| Module | Method and path | Access |
|---|---|---|
| Advisor | `POST /api/ai/chat` | JWT |
| Advisor | `GET /api/ai/conversations` | JWT |
| Advisor | `GET /api/ai/conversations/{id:guid}` | JWT |
| Advisor | `DELETE /api/ai/conversations/{id:guid}` | JWT |
| Advisor | `POST /api/ai/conversations` | JWT |
| Advisor | `POST /api/ai/loan-scenario` | JWT |
| Advisor | `POST /api/ai/purchase-scenario` | JWT |
| Advisor | `POST /api/ai/financial-plan` | JWT |
| Advisor | `GET /api/ai/suggested-questions` | Public |
| Analytics | `GET /api/analysis/financial-health` | JWT |
| Analytics | `GET /api/analysis/forecast` | JWT |
| Analytics | `GET /api/analysis/commitments` | JWT |
| Analytics | `GET /api/analysis/summary` | JWT |
| Analytics | `POST /api/analysis/optimize-budget` | JWT |
| Analytics | `POST /api/scenarios/loan` | JWT |
| Analytics | `POST /api/scenarios/loan/compare` | JWT |
| Analytics | `POST /api/scenarios/what-if` | JWT |
| Analytics | `GET /api/analysis/cash-flow` | JWT |
| Budget | `GET /api/budgets` | JWT |
| Budget | `POST /api/budgets` | JWT |
| Budget | `PUT /api/budgets/{id:guid}` | JWT |
| Commitment | `GET /api/commitments` | JWT |
| Commitment | `POST /api/commitments` | JWT |
| Commitment | `GET /api/commitments/{id:guid}` | JWT |
| Commitment | `PUT /api/commitments/{id:guid}` | JWT |
| Commitment | `DELETE /api/commitments/{id:guid}` | JWT |
| Commitment | `POST /api/commitments/{id:guid}/mark-paid` | JWT |
| Commitment | `GET /api/commitments/upcoming` | JWT |
| Commitment | `GET /api/commitments/summary` | JWT |
| Commitment | `POST /api/commitments/match-transaction` | JWT |
| Dashboard | `GET /api/analytics/dashboard` | JWT |
| Identity | `POST /api/auth/register` | Public |
| Identity | `POST /api/auth/login` | Public |
| Identity | `POST /api/auth/refresh` | Public |
| Identity | `POST /api/auth/logout` | Public |
| Identity | `POST /api/auth/forgot-password` | Public |
| Identity | `POST /api/auth/reset-password` | Public |
| Identity | `GET /api/profile` | JWT |
| Identity | `PUT /api/profile` | JWT |
| Insights | `GET /api/ai/insights` | JWT |
| Insights | `GET /api/ai/forecast` | JWT |
| Job | `POST /internal/jobs/daily-summary` | Job |
| Job | `POST /internal/jobs/commitment-reminders` | Job |
| Notification | `POST /api/notifications/fcm-token` | JWT |
| Notification | `DELETE /api/notifications/fcm-token` | JWT |
| Settings | `GET /api/settings` | JWT |
| Settings | `PUT /api/settings` | JWT |
| System | `GET /health` | Public |
| System | `GET /health/ready` | Public |
| System | `GET /api/health` | Public |
| System | `GET /api/system/version` | Public |
| System | `GET /api/info` | Public |
| System | `GET /api/categories` | Public |
| Transactions | `GET /api/transactions` | JWT |
| Transactions | `POST /api/transactions` | JWT |
| Transactions | `POST /api/messages/classify` | JWT |
| Transactions | `POST /api/transactions/detected` | JWT |
| Transactions | `GET /api/accounts` | JWT |
| Transactions | `POST /api/accounts` | JWT |
| Transactions | `GET /api/income-rules` | JWT |
| Transactions | `POST /api/income-rules` | JWT |
| Transactions | `GET /api/transactions/{id:guid}` | JWT |
| Transactions | `PUT /api/transactions/{id:guid}` | JWT |
| Transactions | `DELETE /api/transactions/{id:guid}` | JWT |
| Wallets | `GET /api/wallets` | JWT |
| Wallets | `POST /api/wallets` | JWT |
| Wallets | `PUT /api/wallets/{id:guid}` | JWT |

## Phase 1.11 · ledger integrity
- Transaction writes derive direction and totals on the server. Client totals are ignored. Responses include stored fee, direction and totals. Historical rows are not backfilled.
- POST /api/transactions/detected accepts an optional messageHash (up to 256 UTF-16 units). Reuse the same nonblank hash per owner on retries. Blank hashes provide no deduplication. Negative fees return 400.
- POST /api/commitments/{id}/mark-paid returns 404 for unknown or foreign transaction or occurrence references and 409 for an already paid one-time commitment or specified paid occurrence. For recurring retries always send the original occurrenceId. Omitting it selects the next pending occurrence. No wallet debit is introduced.
- Concurrent updates can return 409. Refresh and reconcile before retrying. Detected writes attempt up to three saves after reloading on contention.

## Phase 1.15
- POST /api/commitments/{id}/mark-paid returns 409 if another occurrence already uses the owned transaction. A recurring calendar schedule retains the original due day, clamping only in months that lack that day. Weekly intervals remain seven days.
- Racing first POST /api/wallets calls share a bootstrap key. A concurrent loser can receive 409 and should reload wallets before acting. Detected postings retry against the winner. A client must retain its message hash across retries.

## Phase 1.16 · stabilization candidate

- POST /api/transactions accepts a stable referenceNumber per manual draft (trimmed, maximum 256 characters). Keep the original transactionDate, wallet, merchant, category, amount, currency, type and notes for a retry. The same owner and identical draft return the stored transaction. A conflicting or deleted receipted draft returns 409. Refresh and reconcile before submitting a changed draft. Missing or blank references provide no retry guarantee.
- Equivalent timestamps with explicit offsets match the UTC instant. On wallet contention the server retries a manual save twice. A 503 after contention permits retrying the unchanged request with its original reference.
- POST /api/wallets protects the primary wallet. After setup, a different name or currency, or a new opening amount on an already nonzero opening balance, returns 409. Exact repeats preserve the current balance. An empty default wallet created during registration can be named at setup. Same-name initialization from a zero opening balance remains supported. Multiple wallets still require a product decision.
- For bill calendar fields only, legacy 21:00 values with or without Z represent midnight in Riyadh on the following date. This interpretation does not migrate stored values. Recurrence retains the original day and includes the end date. The current spending context counts unpaid due dates from today through month end. Cash flow totals sum projected points from tomorrow through the selected horizon. Schedule remainingPayments counts occurrences within the returned horizon, including the displayed one.
- Settings persist per owner. Disabled classification or chat returns 403. Unknown or foreign chat references return 404. Daily summaries and bill reminders follow saved preferences. Delivery is unconfirmed until a real transport succeeds.
- New access tokens require a live device session. Logout revokes that session. Refresh rotates the secret within an absolute 30-day session. Pre-migration clients must log in again. Readiness checks include the three new tables.
- Send calendar dates as midnight UTC for the chosen Riyadh calendar day. Legacy 21:00Z midnight inputs are normalized to the next UTC date at midnight. Transaction timestamps represent instants. Dashboard category totals include all returned categories, with no top-five cutoff.
