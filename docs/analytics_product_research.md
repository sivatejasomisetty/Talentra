# Talentra analytics product and measurement guide

## What the reference products support

[LinkedIn's ATS integration overview](https://business.linkedin.com/hire/hiring-integrations/ats-integrations) describes full-funnel reporting and comparing sources by hires. Talentra's source comparison pairs the share of applications with the share currently marked joined. These shares answer different questions. A channel with 10% of applications and 20% of joins contributed disproportionately to the observed joins. That finding alone cannot establish causality, cost efficiency or quality of hire.

[Naukri's recruiter guide](https://www.naukri.com/recruit/learning-center/guides/job-posting) describes job performance reporting and applicant distributions such as experience and skills. Talentra currently measures applications per role, job locations and **skills requested by jobs**. Applicant skills and salary distributions would require separately authorized cohorts, consent review, small-group disclosure controls and sufficient sample sizes. Keep candidate contact details out of aggregates.

[Greenhouse's pass-rate methodology](https://support.greenhouse.io/hc/en-us/articles/115002181843-Calculate-pass-rates-based-on-applicants-that-enter-and-exit-a-stage) explains how skipped stages affect a funnel. For Talentra, count actual entries and subsequent exits from status events. Preserve a separate series for skipped stages. Do not infer a screening event from an offer. These public examples describe product behavior. They provide no evidence about vendors' private database designs or refresh intervals.

## Docket traceability

The supplied 12-page docket references Section 8, but ends with the Section 7 backlog and sign-off. No separate Section 8 KPI inventory appears in this copy. Treat the following definitions as Talentra proposals unless the team confirms another edition.

| Docket work | Concrete evidence to deliver | State |
|---|---|---|
| B49, B52, B55, B58 | Analytics entities, grain, relationships, columns, keys, refresh | Logical proposal below. Warehouse implementation outstanding |
| B61–B69 | Seed and query evidence, including analytics | Local capture plus post-load audit scripts. Record actual run results separately |
| B70–B74 | Top ten query percentiles, index comparisons, partition strategy, 10M profile and 100M application extrapolation | Measure under a documented hardware and data profile. Report cold and warm runs separately |
| B75–B79 | PII classification, threat model, actor isolation and audit | Add negative live tests for revoked membership, blocked candidates and dual-role recruiters |
| B80–B82 | Timed backup, isolated restore and sign-off | Verify constraints, counts and representative authorization after restore |

## Operational views

Each workspace measure uses the API's authorized snapshot and visible, non-deleted roles. A job stays with its owner tenant. A university grant never creates another application. Current registrations use active tenant affiliations. Render source charts from the same transaction as the headline totals.

| Question | Definition and boundary | Availability |
|---|---|---|
| Where do applications and joins come from? | Within the selected submissions, source count divided by all applications, alongside source joined count divided by all joined applications. Zero denominator displays a dash | Implemented for all submissions and the recent 30-day cohort |
| What needs attention? | Submitted more than seven days ago and currently applied. Seven days is a fixed demonstration assumption. A submission may have been read or reopened | Implemented. Interpret as a review cue |
| How long until joining? | Median days from submission to first joined event for applications with an observed event. Exclude missing events and flag impossible dates | Existing median. Negative or inconsistent dates need data-quality investigation |
| Is the job getting attention? | Published job count and applications by job. A true view-to-apply rate needs deduplicated view events and a defined attribution window | Volume available. View conversion pending |
| What progresses? | For each entered stage, report observed forward exits, rejection or withdrawal, still open and skipped separately. Set a fixed follow-up window for cross-cohort comparisons | Event analysis pending |
| Are history records complete? | Applications with no status event divided by visible applications. One event alone cannot demonstrate a complete history | Missing-event count available |
| Do offers turn into starts? | First accepted, then first joined by application with comparable observation windows. Keep rescinded and pending offers explicit | Requires verified acceptance events |
| Are gigs filled safely? | Confirmed assignments against capacity per time window. Count overlap or capacity rejection reasons from authorized outcomes | Separate gig lifecycle. Proposed |
| Is ingestion healthy? | Endpoint markers, insert duration, wait category, concurrent writers, lock blocking and capture age. Use post-load exact counts separately | Local monitor only |

The scale seed assigns source and status from the same sequence using modulo 5 and modulo 100. Every synthetic joined row is therefore a campus application. Submission times are backdated. A generated status-event timestamp may reflect loading time. Never use these data to rank real channels, prove speed to hire or claim commercial outcomes. Keep this deterministic dataset for scale evidence and use a separately identified, independently distributed fixture for business-quality demonstrations.

## Proposed reporting model

The following names describe future objects. They have no effect on ChartDB, migrations or grants.

| Object | Grain and keys | Required data |
|---|---|---|
| dim_date | One calendar day, integer date key | date, UTC month, quarter, year |
| dim_job_version | One job version within a tenant, bigint surrogate | tenant and job UUIDs, category, city, employment type, effective timestamptz range with no overlap |
| dim_source and dim_status | One controlled lookup value per dimension | integer key, unique canonical text key and display label |
| fact_application | One canonical application, unique tenant and application UUID pair | job version, source, submission date, submitted_at timestamptz, current status, nullable first_joined_at |
| fact_status_event | One immutable source event, unique event UUID | tenant and application composite FK, status keys and changed_at timestamptz |
| agg_job_source_day | Tenant, job, submission day, source and status | Nonnegative bigint counts, updated_at and source watermark |

Use non-null keys except optional lifecycle milestones. Treat job and application UUIDs as restricted internal links. Exclude names, email, CVs, contact information and credential material. Build joins against tenant-qualified keys. Recheck current entitlement at read time. Precomputed counts cannot be served where a grant, privacy block or job assignment changes which underlying rows are visible. In that case recompute at authorized grain or deny the view.

Start with a proposed 15-minute incremental refresh and daily reconciliation. Track a durable change sequence covering updates, deletes and late status events. A timestamp on submission alone misses those changes. Upsert by immutable source key, rebuild affected partitions of the aggregate logically, and commit the watermark with the refreshed rows. Replaying the same inputs must yield the same counts. Retain transaction reads for current operational decisions. Time the queries before selecting polling frequency or physical partitioning.

## Handoff and deployment

1. Keep ChartDB and the application as separate deployment roots. Verify the live schema version against the migration ledger before refreshing the diagram. Exclude local captures, secrets, the benchmark database, dumps and SQL tooling from the web deployment.
2. Serve the dashboard and private API through one HTTPS origin or an explicitly protected routing layer. Register the exact provider callback for each environment. Check OIDC, V025 account mapping, membership, assignment and RLS before enabling a workspace. Keep the runtime role distinct from the migration owner.
3. Keep bulk ingestion on a private worker near PostgreSQL. [Vercel Functions have execution-duration limits](https://vercel.com/docs/functions/configuring-functions/duration). A multi-hour seed must survive browser closure, deployments and retries. Record job ID, deterministic batch bounds, committed row count, elapsed time and a single-writer lease before adding unattended resumption.
4. Benchmark the operational API on an isolated copy. Record query percentiles, data age, active connections, failed refreshes and ingestion throughput. Test cancellations, source-total mismatches, access revocation, expired tokens and a restore before client rollout.
