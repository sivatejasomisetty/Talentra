# Talentra logical and physical architecture

## 1. Business boundary

Talentra is a white-label recruitment and workforce platform. The primary system of record is PostgreSQL. A modular monolith API owns the transactional workflows; background workers own integration delivery, notifications, reconciliation and reporting refreshes. External services remain outside the database boundary.

```mermaid
flowchart LR
  C[Candidate / Gig worker] --> API[Private Talentra API]
  U[University / TPO] --> API
  E[Employer / Recruiter] --> API
  A[Platform administrator] --> API
  X[Consultant] --> API
  API --> AUTH[External identity provider]
  API --> PG[(PostgreSQL / Neon)]
  API --> OBJ[Resume object storage]
  PG --> OUT[Transactional outbox]
  OUT --> W[Background workers]
  W --> N[Email / SMS / Push providers]
  W --> PAY[Payment provider]
  W --> KYC[KYC / company / tax providers]
  W --> GIG[External gig fulfilment]
  PG --> BI[Analytics views / extracts]
```

## 2. Two logical planes

### Plane A — global person identity and candidate-owned data

`identity.user_account` is the platform login identity. A candidate has one canonical `profile.candidate_profile`, plus contact, education, experience, skills, languages, projects and resume metadata. The candidate can affiliate with more than one tenant through `profile.candidate_tenant_affiliation`.

A candidate profile is not owned by one university or employer. The candidate grants a purpose-limited view through `profile.candidate_access_grant`, application visibility through `recruitment.application_visibility_grant`, and can block a user or organisation through `profile.blocked_party`.

### Plane B — tenant workspace data

A tenant is a university, employer, agency or other customer workspace. `tenant.tenant_membership` gives a user access to the workspace; `tenant.tenant_role_grant` adds a role. An organisation hierarchy sits below a tenant. Jobs and applications belong to the job-owning tenant, not to the candidate's university.

The same candidate can be in several university cohorts, apply to jobs from multiple employers, and use the marketplace without creating duplicate candidate records.

## 3. Canonical relationship map

```mermaid
erDiagram
  USER_ACCOUNT ||--o| CANDIDATE_PROFILE : owns
  USER_ACCOUNT ||--o{ TENANT_MEMBERSHIP : joins
  TENANT ||--o{ TENANT_MEMBERSHIP : contains
  TENANT_MEMBERSHIP ||--o{ TENANT_ROLE_GRANT : receives
  TENANT ||--o{ ORGANISATION : contains
  ORGANISATION ||--o{ JOB_REQUIREMENT : posts
  JOB_REQUIREMENT ||--o{ JOB_TEAM_MEMBER : assigned_team
  USER_ACCOUNT ||--o{ JOB_TEAM_MEMBER : recruited_by
  CANDIDATE_PROFILE ||--o{ APPLICATION : submits
  JOB_REQUIREMENT ||--o{ APPLICATION : receives
  APPLICATION ||--o{ APPLICATION_STATUS_EVENT : history
  APPLICATION ||--o{ APPLICATION_VISIBILITY_GRANT : shared_with
  CANDIDATE_PROFILE ||--o{ CANDIDATE_ACCESS_GRANT : grants
  TENANT ||--o{ CANDIDATE_ACCESS_GRANT : purpose_scope
  CANDIDATE_PROFILE ||--o{ BLOCKED_PARTY : blocks
  JOB_REQUIREMENT ||--o{ SOURCING_REQUEST : may_need
  SOURCING_REQUEST ||--o{ CONSULTANT_ENGAGEMENT : invites
  CONSULTANT_ENGAGEMENT ||--o{ SOURCED_CANDIDATE : delivers
  USER_ACCOUNT ||--o| GIG_WORKER_PROFILE : has
  GIG_WORKER_PROFILE ||--o{ GIG_APPLICATION : applies
  GIG_REQUEST ||--o{ GIG_APPLICATION : receives
  GIG_APPLICATION ||--o| GIG_ASSIGNMENT : accepted_as
  TENANT ||--o| WALLET : owns
  WALLET ||--o{ WALLET_LEDGER_ENTRY : records
  TENANT ||--o| LICENCE : subscribes
  LICENCE ||--o{ SEAT_ALLOCATION : allocates
```

The diagram is logical: the actual SQL DDL contains composite tenant foreign keys and partial unique indexes that are not all drawn above.

## 4. Schema ownership

| Schema | Responsibility | Representative tables |
|---|---|---|
| `master` | Stable lookups and taxonomies | `lookup_value`, `lookup_translation`, `country`, `currency`, `skill` |
| `identity` | Login identity and consent | `user_account`, `consent_record`, verification records |
| `security` | Roles, audit, error and access context | `role_definition`, `platform_role_grant`, `audit_event` |
| `tenant` | Tenant boundary and roles | `tenant`, `tenant_membership`, `tenant_role_grant` |
| `organisation` | Legal entity, hierarchy and locations | `organisation`, `organisation_identifier`, `organisation_location` |
| `profile` | Person-owned candidate profile | `candidate_profile`, `candidate_skill`, `candidate_access_grant`, `blocked_party` |
| `recruitment` | Jobs, applications and pipeline | `job_requirement`, `job_team_member`, `application`, `application_status_event` |
| `sourcing` | Consultant sourcing engagements | `sourcing_request`, `consultant_engagement`, `sourced_candidate` |
| `gig` | Separate gig marketplace | `gig_worker_profile`, `gig_request`, `gig_application`, `gig_assignment` |
| `billing` | Wallet and payment accounting | `wallet`, `wallet_ledger_entry`, `payment_order`, `invoice`, `refund` |
| `licensing` | Plans, seats and devices | `licence`, `subscription_period`, `seat_allocation`, `registered_device`, `user_session` |
| `communication` | Preferences and notification delivery | `notification_preference`, `notification_delivery` |
| `integration` | Reliable provider handoff | `outbox_event`, `inbox_event`, source mapping/sync records |
| `analytics` | Read-only reporting views | application pipeline, job funnel and gig capacity views |
| `support`, `learning`, `community` | Selected Tier 2 foundations | support tickets, FAQs, courses, enrolments, posts/reactions |

## 5. Main write workflows

### Candidate applies to an employer job

1. API authenticates candidate and sets candidate + target employer tenant context.
2. Candidate searches only published jobs.
3. `recruitment.application` is inserted with unique `(job_requirement_id,candidate_profile_id,attempt_number)` and an active-pair uniqueness rule.
4. The insert trigger creates a purpose-specific `profile.candidate_access_grant` for the employer tenant and writes an initial status event.
5. Recruiters see the application only if assigned to that job. Employer tenant admins have the broader employer workspace view.
6. A university sees a read-only application projection only after an explicit candidate-authorized visibility grant.

### Recruiter works an assigned job

A recruiter requires both active tenant membership and an active `recruitment.job_team_member` row for that job. The recruiter cannot search all candidate profiles merely because they belong to the employer tenant. The query and RLS policy must agree on the assignment scope.

### Consultant sources candidates

1. Employer creates `sourcing.sourcing_request` for a job that is open to consultants.
2. Employer creates an invitation row in `sourcing.consultant_engagement`.
3. Consultant accepts or declines using `sourcing.respond_to_engagement()`.
4. Only accepted engagements allow sourced-candidate submissions. The trigger checks the job is consultant-open and that the candidate has not blocked the employer or consultant.
5. The trigger grants purpose-limited candidate access and the audit trail records the actor.

### Gig assignment

1. A requester publishes a gig request with a time window, price/rate and capacity.
2. A gig worker applies to the request.
3. The requester accepts or rejects; no two-way bidding model is used.
4. The acceptance function locks the request row, checks capacity, creates the assignment and updates the accepted count in one transaction.
5. A GiST exclusion constraint prevents overlapping accepted time windows for the same gig worker. An exclusion failure rolls back the entire transaction.
6. The accepted assignment is handed to an external fulfilment service; Talentra stores the external handoff reference and reconciled status.

### Wallet debit / credit

All wallet movement is idempotent. An API request has a stable `idempotency_key` and a SHA-256 `request_hash`. The database locks the wallet row, checks the current balance, updates cached balance, and inserts one immutable ledger row. A repeated identical request returns the same ledger entry. Reusing a key with different parameters fails. A correction is a new reversal/adjustment row, not an update to history.

Wallet credits should only be called after a payment provider webhook signature and payment state have been verified. The general API role intentionally does not receive the credit function.

## 6. Tenant deployment topology

The checked-in model is a **pooled** multi-tenant database: tenants share PostgreSQL tables, business rows carry `tenant_id` where appropriate, and RLS plus backend authorization enforce workspace boundaries. This is the current implementation, not a claim that RLS alone authenticates callers.

Use a **bridge** topology only if measured isolation, residency, or noisy-neighbour requirements justify separating a tenant or tenant group while retaining a shared control plane and common schema/migration contract. Use a **silo** (dedicated database/project per tenant or regulated tenant group) only when contractual isolation, residency, or workload evidence requires it. Both are future deployment options, not implemented modes. Keep tenant IDs and authorization boundaries explicit so a future extraction can be performed without duplicating candidate-owned identity.

## 7. OLTP and analytics boundary

V026 defines a private application star. Each fact references a UTC submission day, source, current status and tenant-qualified job version. The owner refreshes one tenant in a fresh repeatable-read transaction. The daily aggregate is a view over facts. Refresh scans the tenant, removes facts for deleted jobs and updates changed facts. Previous job attributes retain observed validity intervals. Refresh restates applications against the latest observed job version. Historical transitions remain in OLTP. Event facts, scheduling and incremental refresh are pending. No live V026 validation has been recorded.

The private FastAPI dashboard endpoint provides live tenant-scoped aggregates from transactional tables. It must keep its OIDC identity resolution, role check, transaction-local context, and RLS-protected queries server-side. The candidate-registration metric counts active tenant affiliations; it is not a global login-registration count. This API is an operational dashboard, not the docket's analytical warehouse/star schema.

## 8. Scale and seed plan

At hackathon scale, keep PostgreSQL as the transactional system of record and use its full-text indexes for initial discovery. Do not introduce microservices, Kafka, partitioning, or sharding simply for architectural decoration. Measure the fixed query set at controlled row counts, capture plans/latency and storage, identify the first degrading query, then justify any additional read model, index, or partition.

The checked-in benchmark generator is deterministic and synthetic. The docket targets 1 million candidate profiles, 100,000 jobs, and 5 million applications for laptop-scale measurement; 10 million profiles, 1 million jobs, and 100 million applications are an extrapolation target, not a requirement to load them. Benchmark data belongs on adequately sized local PostgreSQL or an owner-approved disposable paid environment, never on a shared/production branch by default. Report actual loaded row counts and table/index size; do not infer completion from a successful seed command.

At a later stage, a dedicated search index, event store, analytical warehouse and per-region data cells may be required. Revisit IDs, tenancy boundaries, residency and search strategy before multi-region or very high write volume.
