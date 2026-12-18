# Agent instructions for Talentra

You are helping implement the Talentra database-first hackathon project. Read `README.md`, `docs/architecture.md`, `docs/security_model.md`, and `docs/decision_log.md` before making database changes.

## Mandatory safety and workflow

1. Treat the teammate-owned Neon project as shared infrastructure. Never delete, reset, restore over, rename, or modify the production branch without explicit approval from the human owner.
2. Start with read-only inspection using Neon MCP: list projects/shared projects, inspect the selected project, list branches, and describe the intended development branch. Do not guess project IDs or branch IDs.
3. Before writes, confirm the exact project, branch, database, and role with the user. Prefer a disposable development branch created from the team's integration branch. Never run migrations on production/main.
4. Never expose, print, commit, or send connection strings, passwords, API keys, tokens, or `.env` contents to chat, logs, or Git. The frontend must never receive a database URL.
5. Do not ask Neon MCP to return a privileged connection string when the user can obtain the required development connection string through Neon Console. Do not write credentials into source files.
6. Never apply all migrations until you have read the ordered migration files, checked that the branch is disposable, and received explicit user approval to write to that branch.
7. Apply schema changes through `scripts/apply_migrations.sh` or the team's agreed migration CI. Do not run ad hoc DDL in the SQL editor. Do not edit an already-applied migration; add a new versioned migration.
8. Do not run the benchmark seed on a shared, production, or limited Neon branch. Start with `seed/demo_seed.sql`; benchmark only on a disposable local/paid branch after confirming the resource budget.
9. Never invent successful execution. Report the exact commands run, branch/database, test results, and errors. Distinguish static review from live database validation.
10. Do not broaden grants or disable RLS merely to make a test pass. Diagnose the policy, ownership, role, or transaction-context issue.

## Architecture invariants

- PostgreSQL is the transactional system of record; the hackathon implementation is a modular monolith.
- Keep the global person-owned candidate profile separate from tenant-owned workspace hiring data.
- One canonical application belongs to the job-owning tenant. University visibility is through explicit visibility grants, not duplicate application rows.
- Recruiter access is job-scoped through `recruitment.job_team_member`.
- Consultant profile access requires an accepted sourcing engagement and candidate permission/block checks.
- Candidate blocking must prevent the blocked party from seeing the candidate.
- Gig work is a separate lifecycle and external fulfilment boundary. Enforce worker time-window conflicts and capacity atomically.
- Wallet ledger and audit/status history are append-only. Use idempotency keys and compensating entries.
- RLS is defense in depth. Runtime roles must not own protected tables, be superusers, or have `BYPASSRLS`.
- Set request identity/tenant context transaction-locally only after backend authentication and membership authorization.
- Do not partition or shard prematurely; benchmark and document evidence first.

## Definition of done for a database change

- A new immutable migration is added with snake_case names and enforced PK/FK/unique/check constraints.
- Relevant RLS policies and least-privilege grants are updated.
- Positive and negative tests cover tenant boundaries and actor permissions.
- Workflow/concurrency tests cover relevant race conditions and idempotency.
- README/decision log/acceptance matrix are updated where needed.
- The change is tested on a disposable PostgreSQL/Neon development branch and results are recorded without secrets.
