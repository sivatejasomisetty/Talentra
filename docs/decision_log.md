# Talentra architecture decision log

## ADR-001 — PostgreSQL as the transactional database

**Decision:** Use PostgreSQL 18 for the hackathon baseline.

**Reason:** Strong relational constraints, transactions, JSONB where appropriate, row-level security, full-text indexes, exclusion constraints for temporal overlaps, and well-supported hosted development workflows. The docket explicitly permits PostgreSQL or MySQL.

**Trade-off:** Team members must learn PostgreSQL syntax and Neon branch/connection conventions. Avoid using PostgreSQL-specific features if cross-engine portability is a project requirement.

## ADR-002 — Modular monolith, not microservices

**Decision:** Keep the transactional domains in one PostgreSQL database, grouped by schema and owned by modules. Use an API and private workers.

**Reason:** Hackathon time is short; correctness and demonstrable query performance matter more than distributed infrastructure. Module boundaries still allow future extraction.

## ADR-003 — Split person profile from tenant workspace

**Decision:** One candidate profile is canonical and person-owned; each university/employer/agency tenant has its own memberships, jobs, pipeline and permissions.

**Reason:** The same candidate can affiliate with multiple universities and apply to many employers. Duplicating candidate rows per tenant causes conflicting personal data and privacy leaks.

## ADR-004 — Explicit purpose-limited sharing

**Decision:** Candidate access uses grants with tenant, purpose, expiry and revocation. University application projections use a separate visibility grant. Blocks override ordinary access.

**Reason:** Tenant membership alone is too broad for candidate PII. It also allows the candidate to control when a university can see employer application progress.

## ADR-005 — Application record belongs to the job-owning tenant

**Decision:** A single application row belongs to the employer/job tenant. University/TPO dashboards query it through a candidate-approved projection.

**Reason:** Avoid duplicated applications, status divergence and reporting ambiguity.

## ADR-006 — Recruiter access is job-assigned

**Decision:** Recruiter candidate/application access requires an active `job_team_member` relationship.

**Reason:** Being part of an employer tenant does not mean every recruiter should see every candidate or requisition.

## ADR-007 — Consultant engagement must be accepted

**Decision:** Consultant access is granted only after an invitation has been accepted for a job explicitly open to consultants.

**Reason:** A boolean flag on a job is not enough to authorize candidate contact or profile disclosure.

## ADR-008 — Gigs are a separate subsystem

**Decision:** `gig` does not reuse normal jobs/applications.

**Reason:** Gig workers have distinct profiles and availability; requesters accept/reject one-way applications; time windows and assignment conflicts matter; fulfilment happens outside Talentra.

## ADR-009 — Wallet ledger is append-only

**Decision:** Cached balance plus append-only signed ledger with idempotency and transaction locking.

**Reason:** Retries and concurrent debits must not double-charge. A fix is a compensating ledger entry, not a rewrite of history.

## ADR-010 — RLS is defence in depth

**Decision:** Database RLS plus API authorization, short transaction-local context, least-privilege runtime roles and explicit audited break-glass access.

**Reason:** Application predicates alone can drift. But RLS does not authenticate a user; the backend must verify identity and set context securely.

## ADR-011 — No early partitioning or sharding

**Decision:** Measure the laptop benchmark first. Partition only when query plans, retention or maintenance evidence justify it.

**Reason:** Partitioning adds uniqueness/FK design constraints and operational overhead. It is easy to overbuild for the hackathon.

## ADR-012 — IDs and scale boundary

**Decision:** Use UUID surrogate keys for the initial design. Do not expose natural identifiers as primary keys.

**Reason:** Easier merging of tenant data and synthetic fixtures; no central sequence coordination between independently created records. At very high volume, benchmark index/storage overhead and revisit UUID version/index locality before a major migration.

## ADR-013 — Keep the shared integration branch small; isolate performance data

**Decision:** Use the shared development/integration branch for reviewed migrations, demo fixtures, and small functional checks. Run laptop-scale benchmark seeding only on local PostgreSQL or an explicitly approved disposable paid branch.

**Reason:** The docket's benchmark includes millions of rows plus status-history, access-grant, and index overhead. Neon's Free plan has per-project storage and compute quotas that make it unsafe to assume the target dataset fits.

**Status:** Repository workflow decision; confirm the team's actual Neon plan, current usage, branch, and spend budget with the project owner before any large seed.

## ADR-014 — Synthetic data is controlled test input, not filler

**Decision:** Benchmark records must be deterministic and synthetic, with documented distributions and intentional data-quality cases (including duplicate-like names and multilingual scripts). Never use real candidate data or arbitrary filler. The hackathon docket's legacy ETL/data migration is out of scope.

**Reason:** This supports repeatable query comparisons and tests the stated data-quality requirements without creating privacy risk or misleading analytics.

**Status:** Adopted for checked-in seeds. The current scale generator covers core account/profile/job/application volume, not every profile child and business domain; do not claim complete module coverage from its row counts alone.

## Repository baseline reconciliation — 2026-12-21

The checked-in migrations include V001-V022. The ERD metadata and `talentra_schema.sql` snapshot cover only V001-V019, so dictionary details for V020-V022 objects are incomplete until those assets are refreshed. Neither the local database migration ledger nor the shared Neon branch ledger/runtime grants was verified in this work; compare the intended disposable target's `public.tal_schema_migration` before applying any migration or claiming it is deployed.

## ADR-015 — Preserve campus and employer ownership boundaries

**Decision:** A campus placement drive remains owned by the university tenant, while a linked job retains its employer tenant as `job_owner_tenant_id`. Placement eligibility records the specific candidate affiliation and placement-purpose consent that authorize it; placement-staff RLS also checks live consent and candidate blocks.

**Reason:** A composite FK that assumes the drive and job share a tenant would reject valid employer-owned jobs shared with a university. The explicit owner reference preserves the canonical job owner, while eligibility authorization prevents a university tenant from treating affiliation alone as candidate permission.

**Status:** Implemented in migration V022 and covered by `tests/campus_integrity_smoke.sql`; neither has been applied or executed against PostgreSQL/Neon in this work. Existing eligibility rows without a matching active affiliation and live placement grant remain present but are inaccessible through the application policy until reconciled.

## ADR-016 — Tenant-scoped live analytics

**Decision:** Serve dashboard aggregates through the private FastAPI backend. Verify OIDC identity, resolve the internal account through a narrow database function, check tenant role and RLS context, and return no candidate-level data to the browser.

**Reason:** A file upload/export flow is not a live operational dashboard, and direct browser database access would expose credentials and bypass the backend authorization boundary. Registrations are defined as active candidate affiliations within the selected tenant; global account totals require a separate platform-authorized analytics design.

**Status:** Implemented in the API and dashboard source. Migration V025 and runtime integration have not been applied or validated against a live database; the hosting Talentra app must supply the authenticated token callback and selected tenant.

Module ownership uses the role labels in the docket, not named individuals: Phase 1 common modules are team-owned; Phase 2 assigns Administration to Member A, Organisation to Member B, and Gig to Member C; Phase 3 assigns Licences to A, Sourcing to B, and Subscriptions to C; Phase 4 items are team-owned. Replace those role labels only after the actual team confirms its assignments.

## ADR-017 — Partial benchmark reporting and private application mart

Local reporting uses aggregate counts by UTC day, source and status. Channel comparisons are illustrative because the seed couples source and status. V026 stores one fact per tenant and application without a person identifier. Composite keys prevent cross-tenant job references. Owner-only access and default-deny RLS keep the runtime API on authorized transactional data. Refresh publishes facts and snapshot time atomically.

Run tests/application_mart.sql on a disposable demo database after runtime grants. For concurrency, hold a repeatable-read transaction open after refreshing the demo employer in session A. In session B refresh the same tenant under repeatable read and expect SQLSTATE 55P03. Roll back both. Commit two fresh refreshes with unchanged inputs and compare daily totals and job keys. Then change a job city and verify a single current job version remains. Measure refresh time and disk use before scheduling.

## ADR-018 - Separate university outcomes and employer hiring

Use the authenticated university workspace to derive the placement report from active, purpose-specific grants. Joining employer jobs would hide records under RLS. A drive decision is an assessment in the university, independent of an employer's current application status. The dashboard keeps the denominators separate and rejects impossible totals.

V027 serializes share and revoke on the candidate profile. Requests include the last observed grant ID and timestamp. A stale request returns a conflict. Expired consents are retired before creating a new one so past visibility and eligibility do not silently resume. The legacy grant helper remains internal to the new entry point. Pending evidence includes restricted-role SQL, contention and authenticated browser validation on a disposable target.

## ADR-019 - Publish screening questions with the job

A new job and its screening form become visible at the same commit. V028 limits form creation to the workspace administrator who created the job in the current transaction. The function checks the verified employer and assigned recruiter, validates the entire form and refuses an existing form or application. The editor offers up to 20 questions with up to 20 choices each. This keeps authoring bounded while existing candidate forms retain their previous limits. Reordering and deletion happen in the draft. A published form has no edit endpoint.

The queue lists application summaries. Opening responses separately permits a fresh authorization check and an audit event without persisting the free text in the audit record. Field verification remains pending on a disposable target.

## ADR-020 - Keep capacity reserved during external cancellation

V029 enqueues a handoff in the assignment transaction. The first delivery lease marks the boundary after which a provider may have acted. A worker can suppress an unclaimed delivery and release a place atomically. After dispatch a cancellation remains pending until the provider reports its decision or work progresses. V024 remains responsible for releasing capacity. The original application keeps its acceptance history. A cancelled assignment determines the worker-facing status.

Provider snapshots replace per-assignment amounts. Duplicate events cannot add earnings. A changed body under a reused event ID is refused and earlier observations cannot overwrite current values. One worker report groups the latest amounts by currency with independent coverage counts. PostgreSQL execution and external delivery verification remain pending.

## ADR-021 - Keep contact numbers separate from sign-in

V030 applies the documented India prefix rule independently to login and contact numbers. An existing contact with no country stays unknown. The editor requires an active country for new values. It never guesses the prefix from a person's address. The personal contact workflow uses a row version and stable ID to reject both a stale replacement and an edit from before a deletion and recreation. The person can remove a primary contact without changing sign-in details. Only the operation name goes into the personal activity record alongside actor and profile IDs.

The current hiring API allows one application per person and job. It treats a prior submission as existing after withdrawal or rejection. The schema has an attempt number and a partial uniqueness constraint for active applications. No cooldown duration was supplied. Reopening a position under a new job ID remains independent. Changing the same-job rule requires a product decision.

## ADR-022 — Separate national indicators, workspace outcomes and demonstrations

REQ-MKT, REQ-ENTRY, REQ-SCOPE and REQ-DEMO in the [delivery plan](lifecycle_plan.md) govern the entry journey. Published Indian industry activity gives visitors evidence they can inspect without company access. The editor checks the dated extract against its source PDF. No browser needs a publisher account or database credentials. A static edition trades automatic freshness for reproducible source figures. Display the period and link to the publisher.

Keep the existing root identity callback and shared report URLs. A role link selects a starting view, while the API still verifies the identity and workspace. The simulation has a dedicated route. Legacy filtered public links redirect there using only recognized filter names. Separate the measured benchmark so the volume of database test rows cannot imply customer adoption.

## ADR-023 — Discover only personal staff memberships

REQ-DIRECTORY removes the need for a staff member to remember an opaque workspace ID. V031 adds a read-only function with a fixed search path and a single role filter. Identity comes from transaction-local context. Tenant and membership table policies remain scoped to the active workspace. The directory cannot be used in a selected workspace, accept another account ID or enumerate unrelated tenants.

The same membership and role helpers protect direct links and new requests after revocation. They now require active accounts, tenants and role definitions, started memberships and effective grants. A listed tenant is a navigation hint. The backend must repeat authorization on every request. A single active match can open automatically. Multiple matches require a choice to avoid acting for the wrong employer. Explicit invitations take precedence.

The change adds lookups to authorization paths. Compare latency and query plans under realistic assignments before release. The [isolated demo](qa_v031.md) passed. Keep production rollout pending until the [rollout review](gate_review.md#workspace-directory-rollout) passes.

## ADR-024 — Separate benchmark job families from simulated demand

The partial V024 export contains five repeated titles, three staffing categories and three employment types. Its generator couples title, channel and status. On 28 December 2026 two offline scans reproduced the same monthly extract. All 1,752 daily source and status counts agreed with the published snapshot. See the [handoff check](database_handoff.md#offline-category-check).

Use the verified aggregates in Studio and the evidence page. Withhold the breakdown if capture time, job inventory totals or monthly counts disagree. Preserve empty source cells for comparison. Keep Hardware and other illustrative categories in the simulation. Release reviewers must verify any new title mapping against the next approved export. A restore drill and tenant-level checks remain separate decisions.

## ADR-025 — Keep the selected hiring role on each request

An account can hold both a recruiter grant and an administrator grant. The previous overview chose the broadest grant, so assigning that person to a single job could still show totals for every job in the workspace. The same fallback could conceal a revocation.

For each hiring report the API verifies the selected role with the existing transaction-local identity and workspace. A recruiter view always filters by assignment and omits tenant affiliation measures. An administrator must select an authorised administrator view to see its totals. The [API contract](backend_integration.md#hiring-report-access) describes the compatibility rule and rollout order. Existing row policies and grants are unchanged.
