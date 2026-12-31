# MIZAN change and decision log

## Phase 1 · 2026-12-31 · Stabilization follow-up

- Codex 1.16 removed sample amounts from salary plans and budget optimization. Bill summaries and projections share a Riyadh calendar with recurring payments and legacy date handling. No data migration.
- Manual saves retry wallet contention and normalize equivalent offsets. Repeated wallet creation cannot replace a differently named wallet. Multi-wallet support and financial policy decisions remain open.
- Hosted proxy configuration requires explicit peers. Direct mode ignores forwarded identity. No deployment or changes to main.
- Verify with Release solution tests and independent LocalDB, mobile and proxy checks. Roll back by selecting the previous reviewed artifact with its matching configuration. No schema changes in this revision.

## Phase 1 · 2026-12-30 · Local candidate

Abdulrahman approved the recovery plan, recommendations, ownership and Phase 1 start. No production deployment, data migration, bank integration or payment execution was included.

- Preserved the local recovery snapshot at 3ce3079. Retrieved origin/main aa6423a and based the recovered work on that history at 8fa803e. The 38 existing changed files include the earlier SMS and authentication work.
- Separated route registration into 13 groups. The 66 baseline method/path pairs remain. Added GET /health/ready and referenced it in Render configuration.
- Restricted volatile databases to Testing, disabled automatic relational table creation and guarded on-demand migrations for SQL Server. Blank default signing and database values require environment-specific configuration. Existing PostgreSQL deployments require provisioned schemas.
- Removed internal job secret fallback and added checks for missing job configuration, readiness and anonymous access to transactions.
- Prepared CI, agent guides, eight engineering documents and a private project workspace. The v1 contract is a design proposal. Integration with live providers, independently reviewed financial fixes and remote CI remain outstanding.

## Verification

Initial extraction revealed a shared commitment mapper dependency. The mapper is now shared with dashboard endpoints. Local Release build passed with zero warnings and errors. All 26 unit and 3 integration-project tests passed after correction. Local restore used cached dependencies with NuGet audit disabled. Security audit remains pending.

Phase 0 reference results were 85 Flutter tests, clean Dart analysis and successful Android debug assembly. Notification initialization warnings occurred in widget tests. No iOS, Docker, live SQL or external delivery result is inferred.

[Task register](TASKS.md) · [Security](SECURITY.md) · [Product requirements](PRD.md)

## 2026-12-30 · 1.11 · local review
- Address DB-01/02, SEC-02, FIN-001/003/007/009/011. See API_CONTRACT and DATABASE_SCHEMA for client and migration requirements. Independent review pending.

## 2026-12-30 · 1.15
DB-03, FIN-015, FIN-016 and FIN-017 addressed on phase1/retest-fixes. Independent retest pending. See API_CONTRACT and DATABASE_SCHEMA.

## 2026-12-31 · 1.16
Manual retry receipts, persisted sessions and preferences, isolated request limits, category validation, calendar boundaries, dashboard totals, removal of synthetic account figures and SQL script guard. See API_CONTRACT, INTEGRATION and DATABASE_SCHEMA. Independent review and financial policy decisions pending.
