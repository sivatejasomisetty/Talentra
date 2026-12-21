# Talentra — Presenter Talk Track (Beginner-Friendly)

Use the diagrams in this order. The goal is to explain the product as a story, not to read out 91 table names.

## 1. Start with the product (Diagram 01)

“Talentra is a multi-tenant recruitment and workforce platform. It brings candidates, universities, employers, recruiters, consultants and gig workers into one system. They use different screens and permissions, but the backend is shared. FastAPI is the planned API layer, while PostgreSQL is the source of truth for business data. External identity, payment, messaging and gig fulfilment providers remain separate services; Talentra stores references and integration status rather than pretending to own those providers.”

Explain the words:
- **Tenant:** a customer workspace, such as a university, employer or agency.
- **Backend:** the server that authenticates requests, checks permissions and runs business operations.
- **Database:** the durable place where Talentra stores its records and enforces relationships.
- **Integration boundary:** a hand-off to an external provider, with Talentra recording the reference and result.

## 2. Explain the key design decision (Diagram 02)

“The database separates person-owned candidate information from tenant-owned business workspaces. A candidate has one canonical profile, but may be affiliated with more than one university or employer ecosystem. A tenant membership answers ‘which users work inside this workspace?’ A candidate affiliation answers ‘which institution or programme is this candidate connected to?’ These are different relationships.”

Then explain controlled sharing:
- `profile.candidate_access_grant` represents purpose-limited access to candidate information by a tenant.
- `recruitment.application_visibility_grant` represents permission for a target tenant, such as a university placement office, to see a particular application.
- These are separate records for separate purposes; one is not a duplicate of the other.
- A recruiter is assigned to a particular job through `recruitment.job_team_member`; being a recruiter does not grant access to every job.

## 3. Tell the hiring story (Diagram 03)

“First, a person has an identity in `identity.user_account`. If they are a candidate, their candidate-owned profile is represented in `profile.candidate_profile`. Education, skills and experience are separate child records, because a candidate can have multiple qualifications, skills and work experiences.”

“An employer organisation belongs to a tenant and creates a job requirement. Candidates apply to that job. The application is one authoritative record, owned by the job’s employer tenant. Status changes are captured as events, so the platform can show the hiring history rather than only the latest status.”

“A recruiter gets access to jobs through explicit job-team assignment. A university can see an application only where an application visibility grant allows it. This avoids creating duplicate applications just to show the same hiring process in another dashboard.”

## 4. Explain why gig work is separate (Diagram 04)

“A standard job is about a longer recruitment pipeline. A gig request is time-bound work with a defined time window, price and capacity. Gig workers also have their own service offerings and availability.”

“When a requester accepts a gig application, the database must protect two things at the same time: the gig request must not exceed its capacity, and the same worker must not be assigned to overlapping active time windows. The design uses a locked request row for capacity and a PostgreSQL exclusion constraint for overlapping assignments. Fulfilment itself happens in an external system; Talentra stores the hand-off reference and reconciled status/earnings.”

## 5. Explain the database map (Diagram 05)

“Each schema is a subject-area folder inside PostgreSQL. It keeps related tables together. For example, `profile` stores candidate profile details, `recruitment` stores jobs and applications, `gig` stores gig work, and `billing` stores wallets and payment records. The `master` schema contains shared lookup values such as countries, currencies and skills.”

Do not read every table aloud. Point out the domains that support the story you just told. Use the inventory image as a reference sheet during questions.

## 6. What the database safeguards do

- **Primary key (PK):** a row’s unique identity.
- **Foreign key (FK):** ensures a referenced parent record exists.
- **Unique constraint:** prevents duplicate values or duplicate relationships.
- **Index:** helps PostgreSQL find rows faster; it is not a security control.
- **Transaction:** makes a set of database changes succeed or fail together.
- **Row-Level Security (RLS):** filters which rows a database role may see or modify.
- **Exclusion constraint:** prevents conflicting ranges, such as overlapping active assignments for the same gig worker.
- **Migration:** a versioned SQL change that evolves the database in a tracked sequence.

## 7. Current implementation status — say this accurately

Repository status reviewed on 2026-12-21 (not live Neon verification):
- The Git repository contains migrations V001–V021. The checked-in ERD metadata and `talentra_schema.sql` snapshot cover only V001–V019.
- Earlier team reports described V001–V019 and reported tenant/RLS, wallet idempotency, and gig overlap/capacity tests passing; those results were not independently rerun in this session and must not be presented as current live-branch evidence.
- The current database migration ledger, runtime grants, and row counts have not been verified.
- A FastAPI foundation has been created; the reported test run had six passing tests and one live database test skipped because local DNS/connection configuration was unresolved.
- The external identity provider and end-to-end authenticated API workflows are not yet complete.
- The 1-million-candidate / 100,000-job / 5-million-application benchmark has not yet been demonstrated.
- The audit identified `security.error_event` as needing further access hardening; do not claim that item is fixed unless a later migration and test prove it.

Always distinguish a team-reported live result from a test that you personally reran.

## 8. Questions a new teammate should be able to answer

1. What is a tenant? Give a university and an employer example.
2. Why are `tenant_membership` and `candidate_tenant_affiliation` different?
3. Why is one application record better than separate copies for employer and university dashboards?
4. How does a recruiter gain access to a job?
5. What is the difference between candidate access grant and application visibility grant?
6. Why does gig work have a separate subsystem?
7. What prevents double-booking and overfilling a gig request?
8. What does RLS protect, and why must the backend still authenticate the user correctly?
9. Why must a teammate add a new migration rather than edit an applied migration?
10. Why is a demo seed not sufficient proof of large-scale performance?

## 9. Suggested 5-minute presentation sequence

- 0:00–0:45 — Diagram 01: product and system boundary.
- 0:45–1:45 — Diagram 02: two data planes and privacy.
- 1:45–3:00 — Diagram 03: candidate-to-application workflow.
- 3:00–3:45 — Diagram 04: gig-specific integrity rules.
- 3:45–5:00 — Diagram 05: schema inventory and database safeguards.
