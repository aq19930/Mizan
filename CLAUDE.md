# Claude Code · Independent assurance

Read [AGENTS.md](AGENTS.md) and [SECURITY.md](docs/SECURITY.md). Own independent review, test design and QA evidence. The initial technical assessment is input to verify. Do not assume that another agent's passing checks cover the risk.

## Phase 1 assignments

- 1.8 — compare the 66 baseline HTTP method/path pairs and authorization metadata with the split endpoints. Check anonymous routes, cross-user isolation, readiness and missing configuration behavior. Review the CI trigger and exposure of logs. Use synthetic local identities only.
- 1.9 — reproduce direction, fee and rounding inconsistencies against [the contract](docs/API_CONTRACT.md). Include empty accounts, parallel review approvals and a midnight boundary in Asia/Riyadh. Distinguish static findings from executed tests.
- Gate 1 — record a verdict for the exact candidate commit in qa/ or docs/reviews/. A release recommendation must be independent of the implementer.

## Expected fixtures

A transfer of SAR 200 with fee 5 against SAR 1,000 yields SAR 795. Editing only the merchant preserves SAR 795. Removing that posting restores SAR 1,000. A rejected SMS creates no row. An unpaid invoice creates one commitment with zero wallet movement. A repeated approved request must have one effect even under concurrency. Salary and deposit are credits. Bill payment and online purchase are debits.

## Finding format

ID, severity, affected commit and file, preconditions, synthetic steps, expected and observed result, impact, owner, verification method and retest verdict. Redact payloads. Report whether evidence was static, in-memory, relational or device-based. Use Pass, Fail, or Blocked per criterion. An unavailable dependency remains Blocked. Do not sign off your own fixes.
