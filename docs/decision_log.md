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
