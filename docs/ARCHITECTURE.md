# Architecture · Phase 1

**ADR-01 accepted by Abdulrahman** — recover the existing five-project modular monolith. One API deployable and one primary relational store. Flutter and a future admin client communicate through versioned HTTP contracts. Independent services require a demonstrated operational need and a separate decision.

## Runtime boundaries

| Boundary | Current implementation | Target responsibility |
|---|---|---|
| Mizan.Api | Program.cs composes middleware and 13 endpoint groups under Endpoints/ | Authenticate, validate requests, map DTOs and errors |
| Mizan.Contracts | Shared request and response records | Stable external representation with explicit versioning |
| Mizan.Application | Engines and interfaces | Orchestrate use cases, enforce ownership and atomic posting |
| Mizan.Domain | Entities and enums | Money, posting direction, obligations and invariants |
| Mizan.Infrastructure | EF Core, providers, identity, messaging | Implement application ports and persistence |
| mobile | Flutter, Riverpod, Dio, local SMS parsing | Capture intent, review and display results |

Existing handlers still call EF directly. Extract one use case at a time behind regression tests. Domain must remain independent of Flutter, HTTP, EF and provider SDKs. Application depends on Domain and Contracts. Infrastructure implements application interfaces. API wires implementations. Avoid cross-module writes from analytics.

## Approved direction and transition

- ADR-02 — SQL Server and EF Core are the target. The PostgreSQL adapter remains available for existing deployments pending inventory, reconciliation and a separate cutover. See [database strategy](DATABASE_SCHEMA.md).
- ADR-03 — OpenAI is the target external provider. Gemini remains transitional. Current SMS classification uses Gemini or local logic. A configured provider alone does not prove a user journey uses it.
- ADR-04 — new contracts use /api/v1. Existing mobile paths remain available. See [API contract](API_CONTRACT.md).
- ADR-05 — SAR primary, UTC instants, Asia/Riyadh reporting days. These policies still require enforcement across legacy handlers.

## Target posting flow

User intent → authenticated command → ownership and idempotency checks → validated decimal money → ledger movement and wallet projection in one transaction → audit entry → committed snapshot → reporting and optional notification.

The shared snapshot takes owner, currency, as-of instant and reporting period. Define posted balance as opening balance plus credits less debits including applicable fees exactly once. A transfer within the owner's accounts has equal principal legs. Include fees once. Derive available funds separately using approved reserves and unpaid commitments in the agreed horizon. Preserve negative posted balances. Resolve any conflicting policy with Abdulrahman before implementation.

SMS intake performs consent and local filtering, specialized extraction, optional approved classification, human review and the same command path. Rejection produces no ledger write. The advisor reads a sanitized snapshot. The model has no posting or payment capability.

## Operational boundaries

/health is process liveness. /health/ready checks access to wallet and transaction tables, not schema completeness. Configuration and delivery are documented in [INTEGRATION.md](INTEGRATION.md). Remaining critical defects are tracked in [TASKS.md](TASKS.md).
