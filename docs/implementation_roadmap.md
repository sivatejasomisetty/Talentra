# Implementation roadmap (database-first hackathon)

## Definition of done for this build

A stakeholder can demonstrate a university and an employer on the same platform, while the database enforces the distinct views each actor is permitted to see. A candidate profile remains canonical, the employer owns the application record, a university sees only approved projections, recruiters are job-assigned, consultants need an accepted engagement, and gig assignments respect capacity and non-overlap. The team can load synthetic data, run a fixed query set, show query plans and row counts, and explain how results extrapolate to the docket's larger target.

Apply the [schema-first AI output control loop](ai_output_control.md) to each phase below. Freeze and validate the artifact shape before generation; validate generated requirements against repository evidence, tests, and human review before implementation.

## Phase 0 — agree the invariants (before coding UI)

- Pick PostgreSQL and freeze the engine version for this hackathon.
- Name the tenant types: university, employer, agency or other workspace.
- Decide the record owner: candidate owns candidate profile; employer owns job and application; employer/requester owns gig request; wallet belongs to a tenant/organisation.
- Agree the meaning of each actor's role and resource scope.
- Agree currencies, UTC timestamps, stable lookup keys, and soft-delete/retention rules.
- Decide the data ownership and sharing path for every cross-tenant relationship.

Deliverables: a one-page actor/permission matrix, a domain glossary and approved schema boundary diagram.

## Phase 1 — foundation and profile

Build: identity, platform/tenant roles, tenant memberships, organisation hierarchy, canonical profile, profile children, tenant affiliations, consents, candidate grants and blocks.

Prove: one candidate can affiliate with two universities without duplicate profile rows; a candidate can revoke a grant; a block overrides an existing access path; email/phone uniqueness and lookup FKs work.

## Phase 2 — recruitment and sourcing

Build: job requirement, job type and status, position/requirements, recruiter assignment, application, application event history, questionnaire, saved job, consultant request/engagement, sourced candidate and outreach.

Prove: candidate applies to a published job; an unassigned recruiter cannot read or update it; an assigned recruiter can see the application and only its candidate profile under an active grant; a consultant cannot read candidate data before acceptance; candidate can grant an affiliated university application visibility.

## Phase 3 — gig marketplace

Build: gig worker profile separate from candidate profile, service offerings, availability, gig request, one-way application, assignment, favourites/blacklists, rating and external fulfilment reference.

Prove: accept capacity is atomic; the same worker cannot receive overlapping active assignments; a failed overlap rolls back the request counter; earnings fields are marked as externally sourced, not computed by Talentra.

## Phase 4 — commercial / operational platform

Build: wallet and immutable ledger, payment order/invoice/refund references, subscription plan, licence period, seat allocation, device/session records, notification preference/delivery, outbox/inbox, support, audit/error.

Prove: one wallet operation is charged once despite retries; the same idempotency key with a different request body fails; seat allocation never exceeds limit; device count is checked at session creation; an outbox event can be retried without duplicate provider side effects (provider idempotency must be implemented by worker).

## Phase 5 — seed, performance and security

- Load small demo data and run functional/RLS/transaction tests first.
- Load safe benchmark defaults on an isolated database, then the docket's full laptop-scale target only on suitable hardware.
- Run all 12 query plans; record warm/cold cache conditions; measure p50/p95/p99.
- For each module, justify at least one useful index by before/after comparison.
- Extrapolate from observed row counts and plans to 10M candidate profiles / 100M applications; identify the first query likely to degrade.
- Record negative security test cases and unresolved risks.

## Hackathon demo flow (5–7 minutes)

1. Platform admin sees the tenant directory and aggregate operational metrics, not unrestricted candidate PII.
2. University/TPO sees its own students, affiliations and explicitly granted application progress.
3. Employer admin creates/publishes a job and assigns a recruiter.
4. Candidate profile applies once; the same application is visible to the employer and, after consent, the university.
5. Recruiter can act only on assigned job; an unassigned recruiter test returns no rows.
6. Employer invites a consultant; before acceptance no sourced-candidate access; after acceptance candidate sourcing is enabled.
7. Gig worker applies to an independent gig request; a conflicting assignment is rejected.
8. Show wallet idempotency and final row-count / explain evidence.

## What to postpone

Do not build a full frontend, live provider integrations, microservices, Kafka, complex global sharding, advanced recommendation ML or a full resume editor in the two-day database hackathon. Model clean integration boundaries, prove the database rules and document the next-stage architecture.
