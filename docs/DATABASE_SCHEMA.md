# Relational schema and migration plan

The current [DbContext](../src/Mizan.Infrastructure/Persistence/MizanDbContext.cs) exposes 15 sets. The [initial migration](../src/Mizan.Infrastructure/Migrations/20260912075239_InitialCreate.cs) uses SQL Server types. Database deployment state is unknown. Never infer a live database version from checked-in files.

| Set | Key relationships and use |
|---|---|
| Users | Id, unique Email, password hash and preferences |
| Wallets | UserId, currency, opening and current balances |
| FinancialAccounts | UserId and account suffix for matching |
| Transactions | Owner, WalletId, optional category and financial account, date, amount, fees, direction and message hash |
| Categories | Classification key and localized labels |
| MerchantRules | Merchant mapping |
| Budgets | Owner, category, month, year and amount |
| IncomeRules | Owner, pattern, minimum, maximum and timing |
| FinancialCommitments | UserId, amount, frequency, next due date and status |
| CommitmentOccurrences | CommitmentId and optional ActualTransactionId |
| DailySummaries | Period spending and balance projections |
| AIInsights | Generated advisory content |
| AIConversations | Owner and conversation metadata |
| AIMessages | ConversationId, role, content and structured response |
| UserDeviceTokens | Owner, device type and active token |

## Invariants and missing controls

Most persisted monetary columns use decimal(18,2). Validate scale before storage. The wallet relationship restricts deletion. Commitment deletion cascades to occurrences. Deleting a linked transaction clears the occurrence reference, so paid status must be reconciled explicitly. The owner and fingerprint indexes do not enforce per-owner SMS uniqueness.

Phase 2 design candidates include a durable session and recovery store, a bounded posting key with unique owner/operation scope, wallet concurrency tokens, immutable adjustment history, user consent settings and a transactional outbox. Confirm foreign-key ownership and duplicate handling under simultaneous writes. These additions are proposals, not applied migrations.

## Transition checklist

1. Inventory each environment read-only. Capture provider, applied migration IDs, schema differences, record counts and per-currency control totals without user data in reports.
2. Compare model snapshot with deployed schema. Identify databases created outside migration history. Rehearse on disposable SQL Server with synthetic fixtures.
3. Generate and review SQL scripts with named source and target versions. Confirm indexes, precision, UTC conversion, permissions and restore procedure. PostgreSQL requires its own verified export and mapping.
4. Require backup and restore evidence, accepted maintenance window and explicit cutover authorization before live work. Stop on unmatched records, duplicate keys or any unexplained balance difference.
5. Reconcile owner counts, wallet balances, fees, payment links and commitments. Keep prior storage available under the approved recovery plan until sign-off.

Phase 1 removes automatic relational schema creation. Explicit migration mode is restricted to SQL Server. No database was migrated. EF InMemory is limited to Testing and cannot establish relational behavior.

## Phase 1.11 · SQL Server
InitialCreate now avoids cascade paths through Wallets and Transactions for empty databases. LedgerIntegrity reapplies both foreign keys for earlier installations. EF clears tracked optional occurrence links on transaction deletion. The database blocks dangling links. Wallet balance and timestamp plus commitment update time participate in optimistic concurrency.
The new filtered unique index covers (UserId, RawMessageHash) for non-null hashes. The migration stops on duplicate or oversized legacy values. Review separately before rollout. No automatic cleanup, historical balance repair or live upgrade. Only fresh synthetic LocalDB schemas were exercised. Existing data and PostgreSQL remain unverified.

## Phase 1.15
LedgerIntegrity explicitly enables QUOTED_IDENTIFIER before creating the filtered index in SQL Server scripts. Regenerate pending scripts from this revision. No additional migration or data rewrite is required for completed installations.
The API derives a stable initial wallet key from the authenticated owner only when a wallet is missing. The primary key serializes competing inserts. This does not constrain future additional wallets or merge existing duplicates. All writers must use the updated implementation before relying on this behavior.

## Phase 1.16 · Stabilization

The third SQL Server migration adds ManualReceipts (composite owner and reference key), DeviceSessions (unique digest, concurrency check and expiry), and Preferences (owner key). Transaction, receipt and balance writes share one EF save. Receipts survive transaction deletion. Legacy rows have no backfilled receipts. No historic balances or duplicate wallets are changed. SQL Server deployment requires a reviewed migration and restore rehearsal before updating API instances. PostgreSQL parity remains unverified.
