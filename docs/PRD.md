# MIZAN · Product requirements

**Owner** Abdulrahman · **Stage** Phase 1 foundation · **Market** Saudi Arabia, SAR first, Arabic and English.

## Project charter

A person managing household spending should be able to explain the balance on screen, distinguish an unpaid obligation from a payment and correct a suggested transaction before saving. Success requires reconciliation of posted movements, transparent missing data and explicit consent. Delivery is phased. No launch date, spending ceiling or external provider purchase is committed.

| Requirement | Observable acceptance | Work |
|---|---|---|
| PFM-01 Identity | Two synthetic users see only their own records. Sign-out and password reset revoke applicable sessions. | 1.8, 2.2 |
| PFM-02 Ledger | Manual entry persists after reload. Updates and reversals reconcile including fees. | 1.9, 2.1, 3.1 |
| PFM-03 Budgets | Dashboard and reports use the same period, accounts, expenses, commitments and reserves. Empty accounts show no sample spending. | 2.1, 3.1 |
| PFM-04 Bills | Unpaid invoices change obligations only. Linking a paid invoice produces exactly one debit. | 2.1, 4.1 |
| PFM-05 Messages | Opt-in Android intake or manual paste produces review. Reject leaves the ledger unchanged. Duplicate approval has one effect. | 4.1 |
| PFM-06 Advisor | Advice is based on verified summaries with uncertainty shown. No model-generated balance or silent invented income. | 5.1 |
| PFM-07 Operations | Admin access is scoped, auditable and denied by default. | 6.1 |
| PFM-08 Release | Supported devices, backups, recovery, privacy and independent QA have evidence. | 7.1 |

## Scope boundary

Software for recording and planning personal finances. Bank account connectivity, moving money, executing bill payments, provider purchases and indiscriminate access to SMS are excluded. A recorded payment describes a user-confirmed past event.

## Acceptance and change control

Codex maintains the technical baseline. Antigravity verifies the journey. Claude independently verifies risk and accuracy. Abdulrahman accepts scope changes and releases. Each change request records reason, impacted requirements, effort, cost, privacy impact, alternatives, decision and rollback. Unknown costs and dates stay unset. Track scope by accepted requirements and unresolved blockers rather than a percentage of tasks.

[Architecture](ARCHITECTURE.md) · [WBS](TASKS.md) · [Decision history](CHANGELOG.md)
