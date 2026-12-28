# Schema-first AI output control

## Purpose

Use AI to populate an agreed artifact, not to decide the artifact's shape. The
machine-readable contract at
[requirement-analysis.schema.json](./schemas/requirement-analysis.schema.json)
defines the structure of a requirement analysis document. A concrete,
repo-grounded example is
[requirement-analysis.example.json](./examples/requirement-analysis.example.json).
The same principle is applied to Talentra's academic project report through
[project-report.schema.json](./schemas/project-report.schema.json), the
populated [report data](./examples/talentra-project-report.json), and its
[readable draft](./talentra_project_report.md).

The schema standardizes output shape; it does not prove that a statement is
true, complete, secure, or suitable for production. Source checks, automated
tests, and accountable human review remain required.

## Six-stage control loop

Run this loop for every work package and every delivery phase in the
[implementation roadmap](./implementation_roadmap.md). Keep the schema version
fixed while generating comparable outputs.

| Stage | Activity | Required output or check |
|---|---|---|
| Discover | Collect the approved brief, repository evidence, actors, constraints, and unknowns. | Source references and explicitly recorded open questions; do not fill gaps by guessing. |
| Define | Agree scope, vocabulary, fields, data types, priorities, and validation rules. | A reviewed, versioned schema and requirement IDs. Freeze the schema before comparing model outputs. |
| Generate | Ask one or more models to populate the same contract from the same source set. | JSON conforming to the frozen schema; no extra sections or invented fields. |
| Analyze | Trace each statement to its source and assess completeness, contradictions, and impact. | Field-level findings, source links, affected components, and identified conflicts. |
| Validate | Run JSON Schema validation, cross-reference checks, relevant project tests, and human review. | Pass/fail results and a completed scorecard; schema validity alone is not acceptance. |
| Refine | Correct content or, when necessary, propose a reviewed schema change. | Updated artifact, recorded rationale, and rerun checks. A schema change gets a new version and requires regenerating affected outputs. |

### Comparisons across models

Give each model the same schema version and source material. Validate each
response independently before comparing values field by field. Keep the source
reference for every disputed statement. Do not select a result by majority
vote: a human reviewer resolves conflicts against the evidence. A stable schema
makes structure repeatable and content comparable, but cannot make factual
errors impossible.

## Requirement artifact contract

The schema fixes four conceptual levels:

1. **Document:** purpose, identifier, and scope.
2. **Sections:** actors, functional requirements, non-functional requirements,
   business rules, assumptions, and open questions.
3. **Parameters:** priorities, triggers, flows, data requirements, acceptance
   criteria, measurable quality targets, and traceability.
4. **Field rules:** JSON types, enumerated values, required properties,
   identifier patterns, string bounds, and allowed additional properties.

Requirement IDs and references must be stable and unique within their
respective collections. JSON Schema enforces the declared structural rules;
reviewers and validation tooling must also check ID uniqueness, resolve
business-rule references, and confirm source references exist. Unknown policy
or product decisions belong in `openQuestions`, not in guessed defaults.

## Apply the loop to the roadmap

| Roadmap phase | Discover and Define | Generate | Analyze, Validate, and Refine |
|---|---|---|---|
| 0 — invariants | Confirm actor scopes, ownership, glossary, and cross-tenant boundaries with stakeholders. | Populate the actor/permission matrix and schema-boundary deliverables. | Resolve ownership conflicts and obtain owner approval before treating invariants as frozen. |
| 1 — foundation and profile | Identify identity, profile, affiliation, consent, and block rules from approved sources. | Specify the profile data requirements and permission behaviors. | Check canonical ownership, multiple affiliations, revocation, block precedence, and corresponding positive/negative tests. |
| 2 — recruitment and sourcing | Identify job ownership, recruiter assignment, application visibility, and engagement lifecycle. | Specify requirements and acceptance criteria for each actor and workflow. | Check job assignment, candidate grants, accepted-engagement gates, university visibility, and test traceability. |
| 3 — gig marketplace | Establish separate gig lifecycle, capacity, time-window, and provider boundaries. | Specify request, application, assignment, cancellation, and external-fulfilment requirements. | Check atomic capacity, overlap prevention, cancellation states, and concurrency evidence. |
| 4 — commercial and operations | Identify wallet, licensing, notification, integration, audit, and support obligations. | Specify idempotency, append-only history, role boundaries, and delivery outcomes. | Check retry behavior, least privilege, ledger immutability, seat limits, and audit evidence. |
| 5 — seed, performance, and security | Record authorized target, synthetic-data assumptions, security actors, and measurable workload. | Produce a test/evidence plan with defined row counts, query set, and metrics. | Reconcile results to the authorized environment and revision; retain failures and open risks, then refine and rerun. |

This mapping applies the control loop to the repository's existing phases 0–5.
It does not rename them or imply that an unrecorded eight-stage process is
already defined here.

## Review scorecard

Score each area **0** (missing or unsupported), **1** (partial or ambiguous),
or **2** (complete and supported by evidence):

| Review area | Check |
|---|---|
| Scope | In-scope and out-of-scope work is explicit. |
| Actors | Each relevant actor and goal is identified. |
| Functional behavior | Triggers, preconditions, flow, and postconditions are testable. |
| Data contract | Fields, types, requiredness, constraints, and sensitivity are specified where relevant. |
| Business rules | Rules are explicit and linked to enforcement points and tests. |
| Quality targets | Non-functional requirements include measurable targets and verification methods. |
| Acceptance | Criteria describe observable outcomes, including relevant denials and failure cases. |
| Traceability | Claims link to source material, affected components, and evidence. |
| Uncertainty | Assumptions and unresolved decisions are visible and assigned for resolution. |
| Consistency | Related requirements do not contradict ownership, authorization, or lifecycle rules. |

Accept an artifact only at **18/20 or higher**, with no zero in scope,
functional behavior, business rules, acceptance, or traceability, and with no
unresolved blocking question. The score is a review aid, not a substitute for
the phase's required tests, security checks, or owner approval.

## Use and change control

- Validate generated JSON against the checked-in schema before review.
- Preserve the schema version and source revision alongside each reviewed
  requirements artifact.
- Review schema changes separately from generated content. Record why a field,
  type, constraint, or enum changed, increment the schema version, and
  revalidate affected artifacts.
- Keep output generation separate from database execution. This contract does
  not authorize SQL, migrations, or writes to any database branch.
- Do not mark requirements or tests complete based only on model output.
  Record the actual commands, test results, target, and remaining gaps.
