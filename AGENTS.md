# MIZAN · Working agreement

Abdulrahman owns product scope, financial policy, provider changes and release approval. He approved the recovery plan and start of Phase 1. Work against [the backlog](docs/TASKS.md) and [product requirements](docs/PRD.md). This approval excludes deployments, real banking connections, payment execution and destructive data changes.

## Ownership

| Lead | Paths | Handoff |
|---|---|---|
| OpenAI Codex | src/**, tests/Mizan.UnitTests, tests/Mizan.IntegrationTests, .github/workflows, Dockerfile, render.yaml, Mizan.slnx, docs/{ARCHITECTURE,API_CONTRACT,DATABASE_SCHEMA,INTEGRATION}.md | Publish contract changes with compatibility tests and migration impact |
| Google Antigravity | mobile/**, future admin/**, GEMINI.md | Map screens to contracts, submit device evidence and UI tests |
| Claude Code | qa/**, tests/Mizan.SecurityTests, tests/Mizan.FinancialAccuracyTests, docs/reviews/**, CLAUDE.md, docs/SECURITY.md | Independent verdict with reproducible findings and retests |
| Shared, coordinated by Codex | AGENTS.md, docs/{PRD,TASKS,CHANGELOG}.md | Record decision owner, scope, evidence and revision |

Paths describe responsibilities. Some future projects do not exist. Initial governance documents are seeded by Codex. Coordinate before changing another owner's files. Keep the original changes of other contributors intact. Never run legacy generators under tools/ as build steps.

## Workflow

1. Check Git status and the task ID. Work on a short-lived branch based on the agreed baseline. Preserve recovery/local-snapshot. Do not force-push or publish secrets.
2. Read [integration instructions](docs/INTEGRATION.md) and [security controls](docs/SECURITY.md). Use synthetic fixtures. Use decimal-safe amounts, explicit currencies and injected business dates for financial logic.
3. Update contracts before consumers. Require explicit approval for a financial posting. AI may suggest and explain. It may never write balances, authorize payments or override calculations.
4. Run applicable checks. Attach commands, results, exceptions, review scope and commit to each handoff. Tests using EF InMemory do not prove relational guarantees.
5. Claude reviews independently. The implementing agent fixes issues and requests retest. A task closes only when its acceptance evidence exists. Abdulrahman approves release.

[Notion project home](https://app.notion.com/p/446b6c84cab0810d9051deda5e787c3c?pvs=204) tracks operational status. The repository owns versioned specs and test evidence. Synchronize by task ID at handoff. No automatic sync is configured.
