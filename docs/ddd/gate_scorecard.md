# Talentra DDD gate scorecard

**Review status:** Baseline assessment, not an official jury score
**Repository revision reviewed:** `09ac915` on `main`
**Review date:** 2026-12-28
**Independent reviewers:** Not assigned

Statuses are evidence labels, not percentages. `Partial` means the repository
contains relevant artifacts or scoped tests but the complete gate condition is
not demonstrated. `Blocked` means a missing authorization, target, or external
evidence prevents a valid pass. A green gate requires independent review.

| Gate | Lifecycle phase | Status | Evidence present | Evidence still required |
|---|---|---|---|---|
| G1 | Discover | Partial | [Stakeholder decision workflow](../stakeholders.md), [acceptance matrix](../acceptance_matrix.csv), [requirements contract](../schemas/requirement-analysis.schema.json), this [requirement docket](./talentra-requirements.json), [competitor coverage](./competitor_coverage.csv), [NFR register](./nfr_register.csv) | Named owner confirmation; answer blocking questions; approved numeric NFRs; map every Must requirement to workflow; confirm missing organiser sections/criteria. |
| G2 | Model | Partial | Migrations through V031, [architecture](../architecture.md), [security model](../security_model.md), [data dictionary](../data_dictionary.md), [decision log](../decision_log.md) | Complete field-level classification, retention/masking/legal review; state transitions and ownership reviewed for each Must workflow; current schema parity reviewed against intended target. |
| G3 | Prove | Partial | [V031 isolated QA report](../qa_v031.md), migration-derived schema tests, functional/RLS/concurrency test fixtures | Full workflow coverage matrix; all rule/NFR positive, negative, boundary, and race tests on approved disposable targets; correct known-answer golden analytics fixture; no full 5M run. |
| G4 | Platform | Blocked | Private FastAPI, integration outbox/inbox, deterministic synthetic seeds, migration runner | External API access/field rights not identified; ingestion is not authorized; remaining 1.9M applications and final grants are pending; full-volume reconciliation and all CI suites not proven. |
| G5 | Insight | Partial | [50-metric planning register](../presentation/kpi_register.csv), tenant-scoped `/api/v1/analytics/overview`, progression API, [research](../analytics_product_research.md), [historical scorecard](../scorecard.md); connected `/insights` now enters the authorized workspace, with mode tests | Reconcile every live metric/export with source query; confirm offer acceptance/retention definitions and refresh targets; distinguish public market data from live first-party data on every route. |
| G6 | Specify | Partial | [Implementation roadmap](../implementation_roadmap.md), [acceptance matrix](../acceptance_matrix.csv), requirements schema and initial docket | Signed PRD/backlog, complete REQ→US→ENT/BR→TC→component→KPI traceability, approved UAT for all Must and denial/recovery cases. |
| G7 | Design | Partial | Existing editorial system and role workspaces; homepage now separates workspace, synthetic sample, and engineering links; [analytics mode tests](../../frontend/insights-route.test.mjs) and connected-mode Next production build | Persona-reviewed responsive prototype; current OIDC/permission path verified in staging; contracts and NFR-to-ADR mappings; accessibility, failure, security, and API contract suites before broader implementation. |
| G8 | Release | Blocked | Local isolated V031 evidence, offline builds/browser tests, release workflow | External identity and representative-tenant verification; remaining scale and performance evidence; independent backup/restore; staging monitoring and rehearsed rollback; named gate sign-off. |

## Release blockers

1. LinkedIn/Naukri API or partner products, data owner, permitted fields, and
   authorization are not identified. Product pages and public market reports
   do not grant data access.
2. The benchmark snapshot is synthetic and partial: 1M profiles, 100K jobs,
   3.1M applications, with 1.9M applications and final placement grants
   outstanding. Do not present these as real active users.
3. Q05 recruiter counts has a historical p95 near 73 seconds over five
   partial-run observations. No representative authenticated runtime-role
   improvement has been measured.
4. The hackathon reference has missing KPI/recovery definitions; no RPO/RTO or
   production SLO should be invented.
5. No named independent gate reviewers or approved production owner/target are
   recorded here.

## How to update

For each change, record phase/step, artifact ID, repository revision, target
environment, exact command, pass/fail result, reviewer, and remaining gap.
Update a status only when its required evidence exists and has been reviewed.
Do not replace missing evidence with model output, a synthetic count, or a
self-awarded percentage.
