# Talentra — PostgreSQL / Neon implementation starter

Talentra is a database-first modular monolith for **PostgreSQL 18**. The public demo uses synthetic data. An [API-backed deployment](docs/vercel_deployment.md) supports OIDC sign-in, hiring, gig reservations, sourcing invitations, billing reports and runtime checks. See [role access and team links](docs/backend_integration.md#team-links-and-administrative-reports). Live identity mapping, database verification, provider integration and recovery testing remain release requirements.

**Team handoff** · [Restore the 3.1M archive, resume ingestion and submit work](docs/team_runbook.md) · [Remaining tasks](docs/remaining_tasks.md)

**Private deployment** · [Build the standalone API wheel](docs/vercel_deployment.md#api-handoff) · [Check the site and API before sign-in](docs/vercel_deployment.md#workspace-checks) · [Verify team access](docs/team_access.md#check-a-shared-hiring-report)

**Performance** · [Compare recruiter job counts](docs/gate_review.md#recruiter-job-counts) in a single read-only benchmark snapshot. Use `python benchmarks/field_report.py --recruiter-only` on the benchmark laptop. The public site displays the saved baseline.

**Team review** · [Five-page PDF](docs/presentation/Talentra-review.pdf) · [Release scorecard](docs/scorecard.md) · [Stakeholder guide](docs/stakeholders.md) · [Interactive dictionary](docs/data_dictionary.html)

**Schema-first reporting** · [AI output control](docs/ai_output_control.md) · [Project report schema](docs/schemas/project-report.schema.json) · [Talentra report draft](docs/talentra_project_report.md)

**Data-driven development** · [DDD working set](docs/ddd/README.md) contains the fixed-shape requirement docket, stepwise stakeholder register, sourced competitor capability matrix, unresolved NFR register, and eight-phase evidence scorecard. The connected `/insights` route uses the authenticated workspace; only the unconnected public build shows the synthetic explorer. Third-party APIs are not connected or authorized by public product documentation.

Open **PostgreSQL → Decision scorecard** at `/evidence#scorecard`. Measures use the displayed synthetic capture. Stakeholders links ten decisions to minimum access and denial cases. The KPI register filters the 50 presentation definitions by business impact and original planning label. Switching perspective has no effect on authentication or database access.

Run `python scripts/scorecard.py` after updating the reviewed benchmark, schema map, stakeholder definitions or KPI register. Use `--check` to check for drift. To refresh the printable team review, install Python Markdown, backend npm dependencies and Chrome, then run `python scripts/render_scorecard.py`. Inspect all five pages before sharing.

**Release checks** · Run `python scripts/verify_release.py` after [installing the test dependencies](docs/gate_review.md#offline-release-check). It tests both website modes on loopback and skips the live database check.

**Browser to PostgreSQL** · The [isolated V031 exercise](docs/gate_review.md#browser-to-postgresql) verifies the private website through FastAPI with test identities and real database permissions. Open the [role results](https://talentraanalytics.vercel.app/evidence#role-access), [stakeholders](https://talentraanalytics.vercel.app/evidence#stakeholders) or [KPI register](https://talentraanalytics.vercel.app/evidence#kpi-register). The public link preserves only the selected section.

**PostgreSQL evidence** · Open `/evidence` for the benchmark heatmap and see the [five-phase review and local verification command](docs/gate_review.md). The public site uses the saved synthetic release. Local evidence is opt-in and stays outside Git.

### Talentra Studio

See [role-based sign-in, local test accounts and metric definitions](docs/login_and_metrics.md). Integrity and query timings are available on the benchmark page.

Open `/studio` for a simulated category ranking, monthly trend, filtered CSV and print view. The simulation assigns each submission one category and preserves monthly application and joined totals. The measured benchmark remains at `/benchmark`.

Authenticated workspaces show the same chart under Demand. Deploy the API and frontend together. The API returns `category_months` grouped by UTC submission month and a first-match estimate from the current visible job title. A title change can reclassify previous applications. Unmatched titles remain unclassified. The separate published job breakdown uses the stored staffing category. Joined counts refer to current application status, not distinct people.

Open `/studio?view=schema` to inspect migration-derived tables and views. Select **Job ownership** to see the tenant and job identifiers together, or **Campus access** to follow a visibility grant to the original application. The [schema build guide](docs/erd/README.md) describes regeneration, offline checks and the limits of the historical ChartDB export. Run `python scripts/verify_release.py` for browser checks.

## 1. Start with the right database branch

Because a teammate is inviting you to their Neon project:

1. Accept the Neon invitation and confirm you can see the shared project.
2. Ask the project owner to create a disposable development branch, e.g. `talentra-dev-<your-initials>`, from the team's integration branch. **Do not run the first migration on `production` or `main`.**
3. Ask the owner to grant you the role/permissions needed to work on that branch. Do not exchange the owner's password or paste a full connection string into chat.
4. Use a direct connection string for schema migrations. Use a pooled connection string for high-concurrency application requests. Keep both URLs in a local `.env` file; never commit `.env`.
5. Migrations should be applied by one designated migration owner / CI job. Feature branches in Git are not database branches; keep both coordinated.

Neon branch names and database branches are independent of Git branches. Use GitHub as the source of truth for these SQL files. Review a migration in a pull request before the team applies it to the shared integration branch.

## 2. Recommended repository workflow

```text
Talentra Git repository
  migrations/V001...V022   -> ordered, immutable database migrations
  seed/                    -> small demo data + opt-in benchmark generator
  tests/                   -> functional, RLS and integrity checks
  benchmarks/              -> 12 measured query plans + timing runner
  docs/                    -> architecture, security, decisions and acceptance matrix

Neon project
  production                -> protected; no developer experiments
  integration               -> accepted schema changes
  talentra-dev-<name>       -> isolated implementation/testing branch
  benchmark                 -> disposable large-volume test branch (or local PostgreSQL)
```

**Never edit a migration after it has been applied anywhere.** Compare the repository with `public.tal_schema_migration` on the approved development branch before applying a new version. The runner stores SHA-256 checksums and stops if an applied migration has changed. The migration directory and generated Studio map end at V031. The original V019 metadata export is historical.

Open [the interactive data dictionary](docs/data_dictionary.html) in a browser to browse the captured columns and open a table-details dialog with its keys, indexes, checks, and RLS status. It is a static schema snapshot; row counts and storage size are intentionally not presented as live values.

## 3. Fastest local setup (Docker)

Prerequisites: Docker Desktop, Git, `psql` client, Bash. PostgreSQL 18 is used by the compose file.

```bash
cp .env.example .env
# Edit .env and choose a strong local-only POSTGRES_PASSWORD.
docker compose up -d
```

The local database listens only on `127.0.0.1:5432`. Then:

```bash
set -a && source .env && set +a
export DATABASE_URL="postgresql://${POSTGRES_USER}:${POSTGRES_PASSWORD}@127.0.0.1:5432/${POSTGRES_DB}"
./scripts/apply_migrations.sh
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f scripts/create_app_role.sql
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f scripts/create_worker_role.sql
./scripts/seed_demo.sh
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/functional_smoke.sql
```

The role-creation scripts create login roles but deliberately do not embed passwords. In a local psql session, set them interactively with `\\password talentra_app` and `\\password talentra_worker`. In Neon, create/set role credentials through the Neon role controls or an approved secure secret workflow. Do not put passwords in SQL source files.

## 4. Apply to the teammate's Neon development branch

After the invitation, open the **development branch**, click **Connect**, select the `neondb` database and the migration-owner role, then copy the **Direct** connection string. Do not post it in chat or GitHub.

On your machine:

```bash
cp .env.example .env
# Paste the direct connection string into DATABASE_URL in .env.
set -a && source .env && set +a
./scripts/apply_migrations.sh
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f scripts/create_app_role.sql
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f scripts/create_worker_role.sql
./scripts/seed_demo.sh
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/functional_smoke.sql
```

The role scripts should be executed by a project/database owner. If the team has already created its own restricted roles, compare grants rather than blindly creating duplicates. `talentra_app` is for the private backend API; it must not be used from browser JavaScript. `talentra_worker` is for private background jobs. Do not share either credential broadly.

The migration runner needs `psql` and `sha256sum`. Do not paste `apply_migrations.sh` into the Neon SQL Editor: it is a shell script, and `psql` meta-commands are not SQL. The individual files under `migrations/` are SQL, but apply them through the runner so checksums and order are recorded.

## 5. Migration order

| File | Purpose |
|---|---|
| V001 | Extensions, schemas, shared lookup/currency/country/skill reference tables, identity and role foundation |
| V002 | Tenant membership, organisation hierarchy, canonical candidate profile, profile children, affiliations, grants and blocks |
| V003 | Job requirements, recruiter assignments, applications, questionnaires, candidate visibility, consultant sourcing |
| V004 | Separate gig-worker profile, offerings, availability, gig requests/applications/assignments, overlap exclusion |
| V005 | Wallet and immutable ledger, subscription/plan, payment and invoice records, licence seats, devices and sessions |
| V006 | Notifications, outbox/inbox integration queues, support and analytics views |
| V007 | Tenant-aware request context and first RLS layer |
| V008 | Lookup values, translations, countries, currencies, skills and role seeds |
| V009 | RLS for profile, sourcing, gig and billing domains |
| V010 | Application lifecycle, status history, wallet operations and session enforcement |
| V011 | Accepted-consultant sourcing candidate access |
| V012 | Consent, verification, source mappings, break-glass, candidate-profile access hardening |
| V013 | Selected Tier 2 learning, referrals, community and resume extensions |
| V014 | Operational RLS and privileged workflow functions |
| V015 | Candidate-approved university application visibility and consultant engagement workflow |
| V016 | Field-level PII grants and final policy tightening |
| V017 | Re-authorised gig acceptance: actor/tenant checks, row locks, audit and exclusion-safe assignment |
| V018 | Request-context platform check and visibility-parameter correction |
| V019 | Tenant isolation and break-glass access for audit events |
| V020 | Updated-at trigger coverage, gig capacity/status consistency, invoice arithmetic integrity |
| V021 | Tenant-scoped campus placement hierarchy and curated market-data tables |
| V022 | Cross-tenant campus job ownership and candidate-consented placement eligibility |
| V023 | Close business-logic and rule-group gaps found in the V001-V022 audit |
| V024 | Remaining integrity and workflow edge cases |
| V025 | Narrow server-side OIDC issuer/subject resolution to an active internal account |
| V026 | Private application reporting mart and refresh |
| V027 | Time-limited placement sharing, withdrawal and stricter cross-tenant application reads |
| V028 | Screening questions at publication, job-specific answers and restricted response visibility |
| V029 | Gig decisions, worker cancellation and tenant-bound provider handoff |
| V030 | Private candidate phone, India calling prefix, verification reset and guarded edits |
| V031 | [Personal workspace directory](docs/backend_integration.md#workspace-directory) and active membership checks |

For V030 review the [phone preflight](benchmarks/phone_preflight.sql) and [deployment checks](docs/gate_review.md#private-phone-rollout) first. In an authenticated Candidate or Student workspace, **Private phone** manages a personal contact. Number changes never replace login information.

[Gig decisions and provider earnings](docs/backend_integration.md#gig-decisions-and-provider-earnings) describes which actions require V029 and how a pending cancellation affects capacity. A separate provider adapter and approved database verification are still required.

### Interactive role walkthrough

On the public build, open `/login` and start with **Recruiter** or **Gig worker**. Use the in-page role switch to follow an application to the candidate or a shift to the employer. The examples are synthetic, run in one tab and reset on sign-out. The [walkthrough](docs/analytics_showcase.md) lists the expected counts and blocked actions.

On the API-backed build, the assigned recruiter can filter the current queue by stage or find applications still in Applied after seven days. The [pipeline endpoint](docs/backend_integration.md#recruiter-pipeline) returns job-scoped counts and the selected page together. Deploy the matching API before the frontend.

### Screening workflow

In the authenticated hiring desk, a workspace administrator with a verified employer and mapped recruiter can add, reorder and preview questions before publishing. A job can have up to 20 new questions in this editor. Candidates answer in the application form. An assigned recruiter can use **Review responses** to see the cover note and answers after a fresh permission check. Reviews are audited. The screen closes after two minutes.

New questionnaire publication requires V028. Jobs without questions still use the original publication path. See [screening answers](docs/backend_integration.md#screening-answers) for the API contract and [QA verification](docs/gate_review.md#quick-role-verification) for the disposable database tests.

### Placement reporting and student permissions

For a public walkthrough, open `/login` in demo mode, choose **Student**, open the sample workspace and select **Share sample application**. Switch to the **Placement officer** sample and open the workspace. The simulated report now shows three joined students among seven sharing students. Revoke the sample access as Student and switch back to see two among six. The independent drive counts stay fixed. The demonstration resets on sign-out or reload and sends no student data to the API.

**Placement officer** opens the university workspace and calls `GET /api/v1/campus/overview`. The chart shows the current status of each shared application. The join rate divides distinct students with at least one joined application by distinct students sharing an application. Two joins by one student contribute two applications and one student. The drive breakdown counts each student once per drive under the current consent rules. Registration windows use the report timestamp and exclude the closing instant.

**Student** can review university permissions before selecting an employer. In **My applications**, choose an application, university and term of 7, 30 or 90 days. Sharing updates the application expiry and retains any longer placement profile grant. Revoking ends placement support and all application shares with that university. Employer applications and other universities remain independent. Refresh the placement report after a change.

The student controls require V027. The API returns 503 for those controls on V026. The local QA creator explicitly stops at V026 using `scripts/apply_migrations.sh --through V026`. The default migration runner targets every available version. Review the target and obtain approval before using it.

On an approved disposable V027 database with demo fixtures and role grants, use `psql -X -v ON_ERROR_STOP=1 -f tests/campus_sharing.sql` with the authorized connection configured locally. The script rolls back. The full local field report also runs a two-session share and revoke check on V027. The offline release check uses simulated login and API traffic and cannot establish live RLS behavior.

## 6. Demo seed vs performance seed

**Demo seed** is a small, human-readable set of actors and records for a stakeholder walkthrough. It creates:

- Platform admin; university admin/TPO; employer admin/recruiter; consultant; candidate; gig worker.
- University and employer tenants and organisations.
- Candidate profile, skill, education, consent/access link, one published job and one application.
- Recruiter assignment, candidate-approved university visibility, accepted consultant engagement.
- One gig request/application, plan/licence/seat allocation, wallet opening balance and ledger row.

Run `psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/campus_integrity_smoke.sql` after the demo seed to check cross-tenant campus job ownership, candidate affiliation and consent, consent revocation, block enforcement, and tenant isolation. The test rolls back its fixture changes.

Run it only once on a clean demo branch. IDs and emails are deterministic for reproducibility.

**Benchmark seed** is separate and should be loaded only into a disposable local database or explicitly approved isolated branch. The safe first-run defaults are 10,000 candidates / 1,000 jobs / 50,000 applications. The docket's full laptop-scale target is 1,000,000 candidates / 100,000 jobs / 5,000,000 applications. To explicitly request that full target:

```bash
CANDIDATES=1000000 JOBS=100000 APPLICATIONS=5000000 ./scripts/seed_benchmark.sh
```

The seed creates deterministic synthetic rows. Five applications per candidate is the mapping ceiling in this generator. It deliberately includes duplicate-like names and multilingual names for data-quality testing. It is **not** a source of real people data.

If a long application insert is interrupted after the candidate/job seed, resume its idempotent application batches with `scripts/seed_benchmark_applications.sh`. Set `DATABASE_URL`, `CANDIDATES`, `JOBS`, and `APPLICATIONS` to match the already-loaded core rows; `BATCH_SIZE` defaults to 50,000. Each batch commits independently and can be safely rerun.

Do not load the full benchmark into a shared development/production branch or a constrained Neon compute. The checked-in scale generator uses SQL `INSERT ... SELECT` (not bulk `COPY`) and also generates status-history and access-grant rows, so total writes exceed the three headline entity counts. It is a core performance fixture, not a complete 1-million-person profile corpus; review its coverage before claiming all docket domains were seeded.

Neon's published Free plan limits, checked 2026-12-20, are **1 GB Postgres storage per project** (20 GB total across Free projects), **100 CU-hours per project/month**, **10 branches per project**, and **5 GB public network transfer per project/month**. See [Neon Free plan quotas](https://neon.com/faqs/free-plan-limits-and-quotas) and [Neon plans](https://neon.com/docs/introduction/plans); limits can change. Keep the shared integration branch to schema plus small demo fixtures. Run bulk performance seeding on local PostgreSQL or an owner-approved disposable paid branch after measuring the projected data/index size and agreeing a compute budget. Check actual Neon usage before creating branches or seeding.

Use the deterministic demo fixture for shared workflow checks. Keep benchmark data synthetic and purposeful: document expected distributions, multilingual/duplicate test cases, and rejected-record counts; do not insert real candidate data or arbitrary filler. The hackathon docket excludes ETL/data migration, so do not import legacy candidate or job records as part of this phase.

## 7. Run the validation suite

Run these on the seeded demo branch as the database owner unless the test says otherwise:

```bash
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/functional_smoke.sql
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/business_workflow_smoke.sql
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/rls_isolation.sql
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/concurrency_and_integrity.sql
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/gig_overlap_test.sql
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/campus_integrity_smoke.sql
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/audit_event_isolation.sql
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f benchmarks/row_counts.sql
```

`./scripts/run_business_tests.sh` runs the functional, business workflow, RLS, concurrency, gig, campus, and audit checks in order and stops at the first failure.

Expected signals:

- Functional smoke checks see the demo tenant, candidate, job, application, gig request and wallet.
- Business workflow smoke checks assert tenant-owned application links, recruiter assignment, active university visibility consent, accepted sourcing engagement, gig capacity, ledger/balance consistency, and funnel totals.
- RLS tests change identity/tenant context and confirm that a recruiter cannot browse all candidates, a TPO only sees explicitly granted applications, and a candidate sees their own profile.
- Wallet idempotency debits once for a repeated request ID and rejects re-use with a different request hash.
- Gig-overlap test accepts one assignment and rejects an overlapping assignment for the same worker without incrementing the second request's accepted count.
- Campus integrity checks reject placement eligibility below the placement drive's CGPA/backlog cutoffs.
- Concurrency/integrity checks cover job row-version transitions, wallet-currency matching, and append-only history; gig-overlap checks cover rating only after completion and capacity release on cancellation.
- Audit-event isolation checks exercise tenant boundaries, write restrictions, and break-glass visibility.

Some tests use the demo IDs and are not designed to run after a large benchmark seed on the same branch. Use separate demo and benchmark branches.

## 8. Live workspace analytics dashboard

Follow the [Vercel deployment guide](docs/vercel_deployment.md) to publish the Next.js dashboard separately from ChartDB.

Start at `/` for the role directory and published Indian hiring trends. `/login` offers a labelled demonstration on public builds or organisation sign-in on API-backed builds. `/simulation` hosts the illustrative hiring report. `/benchmark` holds the measured synthetic PostgreSQL snapshot from 22 December with 3,100,000 applications, 100,000 jobs and 1,000,000 profiles. See the [46-step lifecycle plan](docs/lifecycle_plan.md) for market sources, requirements, tests and open gates, and [frontend setup](frontend/README.md) for the release workflow.


See the [analytics research and metric definitions](docs/analytics_product_research.md), [local import monitoring guide](docs/team_access.md) and [reusable website design prompt](docs/website_design_prompt.md). The source comparison uses the current joined status in each submission cohort. The scale generator correlates status with source, so its source rankings are unsuitable as business evidence.

The connected Next.js website requests the [selected hiring role](docs/backend_integration.md#hiring-report-access) on every overview, progression and CSV refresh. Deploy the API first. Recruiter reports show assigned jobs only, including for users who also hold administrator grants. Placement officers use the separate campus report.

The private FastAPI backend also serves a legacy dashboard at `/analytics`. It calls `GET /api/v1/analytics/overview` with the default role selection and does not ask users to export or upload files. The browser never receives `DATABASE_URL`. For individual sign-in, follow the [team handoff guide](docs/team_access.md). An embedded host can also supply the session before the dashboard runs.

```javascript
window.TALENTRA_AUTH = {
  tenantId: currentAuthorizedTenantId,
  getAccessToken: () => identityClient.getAccessToken()
};
```

The endpoint verifies the OIDC bearer token, resolves its issuer/subject through V025, establishes transaction-local tenant context, checks the workspace role, and returns aggregates only. Candidate registrations on the dashboard are **active candidate affiliations in the selected workspace**, not global platform signups. The response includes candidate and application totals, recent application volume, median time from submission to the first joined event, monthly trends, application sources and statuses, job status/employment/category/city mix, skill demand, the most-applied roles (without candidate details), and missing status-history coverage. These are tenant-scoped OLTP aggregates; V026 defines a separate private reporting mart pending live validation.

When opened without the authenticated host integration (including directly as a `file://` page), the dashboard displays a conspicuous **Demo preview · not live** banner and internally defined synthetic chart values so the visual layout can be reviewed. Those preview values are not queried from or inserted into PostgreSQL and must never be reported as actual Talentra metrics.

After setting local `DATABASE_URL`, OIDC issuer/audience/JWKS settings, and applying migrations plus app-role grants to an approved development database, start the API from the repository root with `python -m uvicorn app.main:app --app-dir backend --host 127.0.0.1 --port 8000` and open `http://127.0.0.1:8000/analytics`. The API checks active membership before calling `security.set_request_context`; the browser-provided tenant ID is not treated as identity proof. No live database query has been verified by this documentation.

For offline benchmark analysis only, `benchmarks/analytics_snapshot.sql` remains available to export an aggregate snapshot. Verify the benchmark relationships first with:

```bash
./scripts/validate_benchmark.sh
```

The runner executes the demo-backed business workflow, tenant/RLS, concurrency, gig, campus, and audit checks, then asserts the exact synthetic scale counts and referential/history coverage. It prints row counts only after all assertions pass.

## 9. Security contract for backend developers

The backend authenticates the user (OIDC/JWT or another identity provider), resolves their tenant membership on the server, then starts a DB transaction and sets request context **inside that transaction**:

```sql
BEGIN;
SELECT security.set_request_context(
  '00000000-0000-4000-8000-000000000005'::uuid, -- authenticated user from server-side token verification
  '00000000-0000-4000-8000-000000000102'::uuid  -- tenant chosen and authorized by server
);
SELECT id,title FROM recruitment.job_requirement ORDER BY published_at DESC LIMIT 20;
COMMIT;
```

The UUIDs above are illustrative demo IDs, not credentials. The API must not accept a user ID as proof of identity from a client request body. The `app.user_id` / `app.tenant_id` settings are trusted server context, **not authentication**. Use transaction-local settings so pooled connections do not leak one user's identity into the next request. Always use parameterized SQL.

RLS is defence in depth, not a replacement for API authentication. The runtime roles must not own the protected tables, must not be superusers and must not have `BYPASSRLS`. Migration owner and API role must be separate. Global platform access is a short-lived, reasoned, audited break-glass path. It intentionally does not grant unrestricted candidate PII access.

Candidate PII and profile discovery are separate. `profile.v_candidate_discovery` is a reduced-field view; date of birth, contact details and sensitive identity values are not part of the discovery projection. Do not add personal fields to public search results without explicit design review, purpose limitation, and authorization.

## 9. Core model decisions

- **Two logical data planes:** the person-owned candidate identity/profile is canonical and can affiliate with multiple workspaces; each tenant owns its own jobs, hiring pipeline, recruiter assignments, sourcing requests, finance and dashboards.
- **One application source of truth:** an application belongs to the job-owning tenant. University dashboards receive an explicit visibility grant; do not duplicate application rows in the university tenant.
- **Resource-scoped recruiter access:** recruiters get access through `recruitment.job_team_member`, not by being members of an employer tenant alone.
- **Accepted consultant engagement:** `open_to_consultants` does not itself grant profile access. The invite must be accepted; sourced-candidate creation is audited and checks candidate blocks.
- **Separate gig lifecycle:** `gig` has separate worker profiles, availability, request, application and assignment rules. It hands accepted work to an external fulfilment system rather than executing work inside Talentra.
- **Transactional wallet:** `wallet.available_balance` is a fast balance cache; every movement is an immutable `wallet_ledger_entry`. Functions use row locks and idempotency keys. Never update a ledger entry to “fix” a transaction; append a compensating reversal.
- **Licensing and device limits:** seat allocation locks the licence row and checks the capacity; session opening tracks device fingerprints as one-way hashes and enforces per-user device caps.
- **Staged scale:** no premature partitioning. Collect real plans and latency first. Search/events/analytics may later become dedicated read models/services; keep the hackathon implementation as a modular monolith.

## 10. What is not yet integrated

This starter models the data boundary but does not connect live external providers. You still need application-layer implementations for: OIDC/identity provider; provider-verified payment callbacks; KYC/company/tax verification; notification delivery; external gig fulfilment; file/object storage for resumes; and a dedicated search service if scale tests prove PostgreSQL full-text search is insufficient. Community, learning, support, and analytics are foundations/extensions—not complete customer-facing modules.

## 11. Suggested team split (3–5 people)

- **Member A — Profile + identity:** identity, candidate profile, education/experience/skills/resume, consent and privacy. Owns `V001`, `V002` parts and profile tests.
- **Member B — Jobs + applications:** job lifecycle, recruiter assignments, questionnaire, pipeline, university visibility, consultant sourcing. Owns `V003`, relevant workflow tests and query set.
- **Member C — Gig + wallet/licensing:** gig requests/availability/assignments, ledger/idempotency, subscriptions, seats and devices. Owns `V004`, `V005`, gig/wallet tests.
- **Member D — Platform/quality (if available):** RLS, integration outbox, seed, benchmark, row-count and performance evidence.
- **Member E / integrator:** merges migrations, validates FK and naming standards, owns README/ERD/demo narrative and architecture defence.

For a 3-person team, combine C and D, and assign one integrator for integration windows. Only one person should apply migrations to the shared integration branch.

## 12. Acceptance evidence for the panel

Bring: (1) ERD and decision log; (2) migration history and row counts; (3) demo stakeholder walkthrough; (4) output of RLS and workflow tests; (5) all twelve `EXPLAIN (ANALYZE, BUFFERS)` plans; (6) repeated-run p50/p95/p99 latency table; (7) index before/after comparison; (8) extrapolation from measured laptop scale to 10M profiles/100M applications; (9) security threat notes and known limitations. Do not claim the target scale was reached unless those rows were actually loaded and counted.

## 13. Important validation status

The package was generated and statically reviewed in this environment. A live PostgreSQL server, `psql`, and Docker were not available here, so these migrations have **not** been executed against a real PostgreSQL instance in this session. Run them first on a disposable local/Neon development branch, and treat any first database error as a migration defect to fix with a new migration before merging.

## 14. Antigravity + Neon MCP handoff

The repository includes `AGENTS.md`, `ANTIGRAVITY_NEON_NEXT_STEPS.md`, and `ANTIGRAVITY_FIRST_PROMPT.md`. After the Neon skills/MCP setup, restart Antigravity, confirm the Neon MCP server is connected, accept the teammate's project invitation, and use the first prompt for read-only inspection. Do not run migrations until the exact disposable development branch has been identified and the owner/user has approved the write. See the official Neon CLI/agent initialization and MCP docs for current integration behavior: https://github.com/neondatabase/website/blob/main/content/docs/cli/init.md and https://github.com/neondatabase/website/blob/main/content/docs/ai/connect-mcp-clients-to-neon.md.
