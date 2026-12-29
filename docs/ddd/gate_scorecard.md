# Talentra DDD gate scorecard

**Review status:** Baseline assessment, not an official jury score
**Repository revision reviewed:** `1e913f7` on `main`
**Review date:** 2026-12-28
**Independent reviewers:** Not assigned

The [acceptance evidence map](acceptance_evidence.csv) links eleven criteria to
the six initial requirements, decision owners and evidence limits. Proposed
stakeholders still need named reviewers. A test path records scope, not a pass.

Statuses are evidence labels, not percentages. `Partial` means the repository
contains relevant artifacts or scoped tests but the complete gate condition is
not demonstrated. `Blocked` means a missing authorization, target, or external
evidence prevents a valid pass. A green gate requires independent review.

| Gate | Lifecycle phase | Status | Evidence present | Evidence still required |
|---|---|---|---|---|
| G1 | Discover | Partial | The [stakeholder guide](../stakeholders.md), [acceptance matrix](../acceptance_matrix.csv), [requirements contract](../schemas/requirement-analysis.schema.json), [docket](./talentra-requirements.json), [competitor review](./competitor_coverage.csv) and [quality register](./nfr_register.csv) identify the decisions and proposed owners. | Confirm named owners, quality targets and missing organiser criteria. Review every required workflow and resolve the four blocking questions. |
| G2 | Model | Partial | Migrations through V031 describe the data model. The [architecture](../architecture.md), [security model](../security_model.md), [dictionary](../data_dictionary.md) and [decision log](../decision_log.md) document ownership. | Review field classification, retention, masking, legal requirements and transitions for each workflow. Compare the schema with the intended deployment. |
| G3 | Prove | Partial | [Isolated V031 checks](../qa_v031.md) cover permissions, workflows and concurrent requests. The [archive check](../database_handoff.md#offline-category-check) reconciles 1,752 daily counts. | Complete positive, denied, boundary and race cases for each rule and quality target. Verify known analytics results and repeat at full volume. |
| G4 | Platform | Blocked | The API and migration runner support local testing. The benchmark reached 3.1 million applications. An offline exercise checks source permissions, row rejection and duplicate handling. | Confirm external source rights and test durable imports before connecting a provider. Finish 1.9 million synthetic applications and final grants on an approved target. Reconcile the full dataset and repeat release checks. |
| G5 | Insight | Partial | The [50-metric register](../presentation/kpi_register.csv), [research](../analytics_product_research.md) and [scorecard](../scorecard.md) define the measures. Connected reports use authorised overview and progression queries. | Verify each live chart and export against the same authorised rows. Confirm acceptance, retention and refresh definitions. Review data labels on every route. |
| G6 | Specify | Partial | The [roadmap](../implementation_roadmap.md), [acceptance matrix](../acceptance_matrix.csv) and [evidence map](./acceptance_evidence.csv) link initial requirements to rules and scenarios. | Approve the product requirements and backlog. Link stories to entities, rules, tests, components and KPIs. Record user acceptance for valid, denied and recovery cases. |
| G7 | Design | Partial | The homepage separates workspace access, synthetic examples and engineering reports. [Route tests](../../frontend/insights-route.test.mjs) cover both build modes. | Review designs with users. Verify sign-in and permissions on staging. Link quality targets to design decisions and run accessibility, failure, security and contract checks. |
| G8 | Release | Blocked | The V031 demo and browser checks cover the local demonstration. The installed API wheel and Next.js proxy passed anonymous route checks and correctly reported an unavailable database. | Run the workspace checks on staging. Verify external identities and representative tenants. Measure performance, restore a backup independently, validate monitoring, rehearse rollback and record named approvals. |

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
