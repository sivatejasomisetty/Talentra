# Talentra Project Report

**Status:** Draft · **Evidence cutoff:** 28 December 2026  
**Project:** A database-first, multi-tenant recruitment and workforce platform  
**Institution, program, authors, and guide:** Not provided  
**University formatting rules:** Not provided

> This draft follows the fixed structure in
> [project-report.schema.json](./schemas/project-report.schema.json) and its
> populated source data in
> [talentra-project-report.json](./examples/talentra-project-report.json).
> It is based on repository documentation, not a live system inspection.
> Obtain the university's prescribed template before submission. No claims of
> live database, production, or full-scale validation are made here.

## Abstract

Talentra is a multi-tenant hiring and workforce platform designed around
PostgreSQL as the transactional system of record. It brings candidates,
universities, employers, recruiters, consultants, and gig workers into one
platform while keeping their data access distinct.

Its database-first design separates a person-owned candidate profile from
tenant-owned workspace data and uses explicit grants, job assignments,
constraints, and transactional workflows to enforce important business rules.
The repository contains versioned PostgreSQL migrations, a private API
foundation, web workflows, synthetic demo and benchmark assets, tests, and
evidence documentation.

Repository materials describe substantial implementation, but also identify
pending live identity, restricted-role, database, provider, scale, and recovery
verification. This report distinguishes design and simulated evidence from
live validation.

## 1. Introduction

Universities, employers, agencies, and other customers need to participate in
recruitment while retaining control over their own workspaces. Candidates may
interact with multiple institutions and employers. Copying candidate or
application records into every tenant risks inconsistent data, ambiguous
ownership, and accidental disclosure.

Talentra uses one canonical person-owned candidate profile and tenant-scoped
hiring data. A private backend mediates user requests, PostgreSQL stores
transactional records, and external services remain integration boundaries.
This report describes the repository's stated architecture and evidence rather
than claiming that every planned production control is live.

## 2. Problem Definition

A user's workspace membership should not automatically authorize access to
every candidate, job, or application. Recruiter access must follow job
assignment; consultant access requires an accepted sourcing engagement;
university access to employer applications requires explicit visibility
permission; candidate blocks must override ordinary sharing.

The platform also has distinct workflow integrity requirements. Gig assignments
must respect request capacity and worker schedule conflicts. Wallet movements
must be retry-safe and append-only. A production-ready system must demonstrate
these controls using restricted runtime roles and real identity and database
integrations, not only schema declarations or simulated UI flows.

## 3. Objectives and Scope

### Objectives

- Maintain one canonical candidate profile across workspaces.
- Represent tenant membership, roles, resource assignments, and candidate
  sharing explicitly.
- Keep employer-owned job and application records canonical.
- Require accepted engagement for consultant sourcing.
- Enforce gig capacity and time-conflict rules atomically.
- Provide synthetic fixtures, workflow tests, query benchmarks, and evidence
  documentation.

### Scope and exclusions

The repository covers a database-first modular monolith with API and web
components. It defers microservices, Kafka, premature partitioning or sharding,
and production-scale claims without measurements. This report covers checked-in
repository documentation and its recorded local or simulated evidence; it
does not assert a live Neon deployment, production readiness, or completion of
the five-million-application target.

## 4. Requirements

### Functional requirements

- Candidates manage a single person-owned profile and may have multiple tenant
  affiliations.
- Employers own jobs and the canonical application records for those jobs.
- Recruiters access a job only through active workspace membership and active
  job assignment.
- Universities see application information only through explicit,
  candidate-authorized visibility.
- Consultants receive candidate access only through an accepted sourcing
  engagement, subject to candidate permission and block checks.
- Gig work has its own lifecycle, capacity management, and worker availability
  rules.
- Wallet operations are idempotent and recorded in an append-only ledger.

### Quality and security requirements

Runtime roles must be least-privileged and must not own protected tables or
bypass row-level security. Backend authentication and membership authorization
must happen before transaction-local identity and tenant context is set. Audit
and status history must be protected from mutation. Sensitive information must
not be exposed through logs or browser database credentials. RLS is defense in
depth; it does not authenticate a caller.

The repository acceptance matrix maps requirements to actors, data models,
tests, and evidence status. Some status entries are explicitly simulated,
partial, or pending.

## 5. Architecture and Design

Talentra is documented as a PostgreSQL-backed modular monolith. A private API
serves candidates, universities, employers, administrators, consultants, and
gig workers. External identity, object storage, payment, messaging,
verification, and gig fulfilment services remain outside the database boundary.

The database groups domains into schemas such as `identity`, `tenant`,
`organisation`, `profile`, `recruitment`, `sourcing`, `gig`, `billing`,
`licensing`, `communication`, `integration`, and `analytics`. Candidate profile
ownership is global and person-centered; jobs and applications belong to the
job-owning tenant. University views use explicit grants rather than duplicate
application rows.

Security combines backend authentication and membership checks with
resource-specific authorization, transaction-local request context,
least-privilege database roles, row-level security, and audit records.
PostgreSQL constraints and transactions support invariants such as idempotent
wallet entries and gig capacity/time conflict handling.

## 6. Implementation

The repository contains ordered SQL migrations, backend and frontend
components, synthetic demo and benchmark assets, tests, and operational
documentation. The migration workflow is versioned and checksum-aware;
contributors are directed to use the migration runner rather than ad hoc DDL.
The project includes hiring, candidate and placement workflows, gig marketplace
behavior, analytics views, schema inspection, and evidence pages.

The exact implementation and evidence status varies by component. Optional
external providers are not all connected. No database changes, migrations, or
Neon operations were performed to prepare this report.

## 7. Verification and Results

Repository documentation records browser checks for role views and workflow
behavior using simulated identity-provider and API responses. The offline
release check deliberately skips live database validation. Some local SQL and
rollback tests are prepared or reported as passed on local PostgreSQL; those
results are not evidence of a current shared Neon branch or production role.

A historical demo benchmark used PostgreSQL 18.7 and a tiny dataset with one
candidate profile, one job, and one application. Its query timings demonstrate
query-plan behavior at demo size only.

A separate saved synthetic snapshot reports **1,000,000 profiles, 100,000
jobs, and 3,100,000 applications**. The five-million-application target and
final visibility grants remain outstanding. The saved Q05 recruiter-count
p95 was approximately **73.051 seconds over five runs** for a partial
benchmark capture. It is an investigation signal, not a validated production
latency or authenticated runtime-role measurement.

No test or live database command was run to produce this report.

## 8. Limitations and Outstanding Work

The repository checklist identifies pending live identity-provider
verification, restricted runtime-role access and denial tests, approved
disposable database checks for recent migrations, provider integration,
full benchmark completion, and restore/recovery evidence. Security controls
must be checked against the actual deployed role and actor context before
production sign-off.

Performance results are based on either a tiny demo dataset or a partial
synthetic benchmark and cannot establish behavior at the full target or in
production. Simulated browser tests do not establish live API or database
authorization.

The university's required report template, section names, font, margins, line
spacing, page limit, and cover-page metadata were not supplied. Those values
are intentionally unspecified and must be obtained before academic submission.

## 9. Conclusion and Future Work

Talentra has a coherent database-first design and broad repository
implementation, but production readiness depends on completing
evidence-based validation. Its central design choice—one canonical
person-owned candidate profile combined with tenant-owned hiring work and
explicit sharing—supports cross-organization recruitment without making
workspace membership a blanket authorization.

Next priorities are to verify the exact approved development database and
runtime roles; complete positive and negative access tests with real
identities; exercise concurrency and idempotency on disposable targets; finish
authorized benchmark and restore evidence; and complete provider and
operational integrations. The team should preserve the distinction between
schema design, local test evidence, simulated browser behavior, and live
deployment proof.

Before submission, replace unknown institutional formatting and ownership
metadata with the university's official project-report instructions, review
every factual claim against the exact repository revision, and render the
validated content into the required document format.

## References

1. [README.md](../README.md) — project overview, migration workflow, and local
   setup.
2. [Architecture](./architecture.md) — system boundary, data planes, schemas,
   and workflows.
3. [Security model](./security_model.md) — threat model, authorization layers,
   and privacy rules.
4. [Decision log](./decision_log.md) — recorded architecture decisions.
5. [Implementation roadmap](./implementation_roadmap.md) — scope, phases, and
   deferred work.
6. [Acceptance matrix](./acceptance_matrix.csv) — requirements and evidence
   mapping.
7. [Delivery review](./gate_review.md) — release and verification procedures.
8. [Benchmark results](./benchmark_results.md) and
   [release scorecard](./scorecard.md) — scoped benchmark evidence.
9. [Remaining tasks](./remaining_tasks.md) — documented outstanding work.
