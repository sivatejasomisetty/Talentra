# Talentra data-driven development working set

This working set applies the supplied eight-phase Talencia DDD playbook to the
existing Talentra product. Its purpose is to make the output shape, decision
owners, data boundaries, validation, and release evidence reviewable before
expanding product behavior.

## Artifacts

- [Requirement docket](talentra-requirements.json): versioned, fixed-shape
  requirements with actors, acceptance criteria, business rules, traceability,
  assumptions, and blocking questions.
- [Stakeholder register](stakeholder_register.csv): stable IDs, decision
  boundaries, minimum data, success measures, denial/recovery cases, and
  approval state. Use it with the five-step [stakeholder guide](../stakeholders.md).
- [Competitor capability matrix](competitor_coverage.csv): public, cited
  product capabilities compared with evidence present in Talentra. It does not
  imply API or customer-data access.
- [NFR register](nfr_register.csv): known measurements and proposals separated
  from targets that still require an owner and approval.
- [Eight-phase gate scorecard](gate_scorecard.md): current evidence labels,
  release blockers, and the proof required to advance each gate.

## Current evidence and boundaries

### Reproduce the release review

1. Open [Release review](https://talentraanalytics.vercel.app/evidence#release-review).
   Choose a gate to see current evidence and remaining work. Switch to
   acceptance criteria or quality targets to inspect the proposed owner.
2. Start with the [stakeholder guide](../stakeholders.md). Trace the business
   decision, minimum visible records, success measure and denial case in the
   [stakeholder register](stakeholder_register.csv). These roles describe
   responsibilities. They grant no permissions.
3. For each criterion, follow its requirement, gate, stakeholder and evidence
   file in the [acceptance map](acceptance_evidence.csv). A blank evidence file
   means no fixture exists. AC-011 still requires an authorised provider batch.
4. From the repository root with backend development dependencies installed,
   run `python scripts/scorecard.py` after changing a register. Review the
   generated documents and the public JSON before committing. Run
   `python scripts/scorecard.py --check` and `python scripts/verify_release.py`.
   The checks validate the docket schema, cross-references, report freshness
   and both website builds. They cannot certify a customer deployment.
5. Record external tests and named approvals separately. The quality register
   holds proposals until metric, target and measurement window are agreed.
   The docket currently contains no approved numerical quality requirements.

### Scope of the current assessment

- The root is a mixed FastAPI/Next.js monorepo. The prescribed profile-json
  decomposition tool did not recognize the repository root or backend as a
  module layout; no LOC estimate or topology split was substituted.
- Current first-party hiring analytics use a tenant-scoped backend API. The
  connected `/insights` route enters the authenticated workspace; only a
  public, unconnected build shows the saved synthetic KPI explorer. These are
  separate data products and must never silently substitute for one another.
- The saved database benchmark is synthetic and partial: 1M profiles, 100K
  jobs, and 3.1M of a 5M application target. These are not real user counts.
- LinkedIn Recruiter and Naukri Resdex materials document product features;
  they do not establish that Talentra has partner status, a customer contract,
  API credentials, or permission to ingest candidate data.
- The Naukri JobSpeak homepage index is a public market signal. It is not a
  Talentra applicant, customer, or placement count.
- Existing UI/API, schema, migration, and isolated local QA evidence is useful
  baseline evidence; it does not prove a live external identity, representative
  tenant, full-scale workload, or independent restore/release sign-off.

## DDD phase application

| Phase | Current work product | Gate state |
|---|---|---|
| Discover | Requirements, stakeholder and competitor registers, open questions, and NFR inventory | Partial |
| Model | Existing migrations, architecture, data dictionary, security model, and decision log are inputs; full field/retention review remains | Partial |
| Prove | Existing isolated V031 tests and partial synthetic benchmark; workload and full scenario coverage remain | Partial |
| Platform | Existing API/outbox/inbox and synthetic fixtures; external data access is not authorized | Blocked for provider ingestion |
| Insight | Existing tenant analytics and 50-KPI planning register; metric-by-metric live reconciliation remains | Partial |
| Specify | Existing acceptance matrix and roadmap plus the initial fixed-shape docket; complete story/test/UAT traceability remains | Partial |
| Design | Existing responsive product and role workspaces; persona review, complete accessibility and NFR contracts remain | Partial |
| Release | Local evidence exists; production, external identity, full-scale, restore, monitoring, and independent sign-off remain | Blocked |

No phase is reported as passed based only on a document or model-generated
review. The status definitions and precise release blockers are in the
[scorecard](gate_scorecard.md). Do not apply a database migration, load a
benchmark seed, or access third-party personal data as part of this artifact
set.
