# Talentra delivery checklist

Reviewed 23 December 2026 against revision b582867, the team pending list, [acceptance matrix](acceptance_matrix.csv), local QA and timing captures, and the partial export. Suggested priorities and owners are for planning. Check off items only with dated evidence. Local captures are machine-specific.

## Database handoff · 29 December

- [x] Check the private partial archive offline and reconcile every scale ID, migration checksum, table security flag and placement grant count. Verify all 1,752 source and status totals against the saved release.
- [ ] An independent operator must [restore to a fresh approved target](team_runbook.md), time validation and check role boundaries before resuming ingestion. The archive belongs to the V024 benchmark.

## Hiring activity · 29 December

- [x] Reuse the permitted application set for job rankings and chart totals. Check five inline scopes and verify that an assignment-only request skips affiliations.
- [x] Test the [monthly joined share](backend_integration.md#hiring-overview-and-monthly-activity) for mixed job families, missing months, source selection and UTC month boundaries.
- [ ] Performance owner to measure sparse and dense assignments under the approved application role. Compare temporary disk use and latency against `7a4a4cc` and keep the Q05 owner benchmark separate.

## Market analysis · 29 December

- [x] Verify the published monthly and combined industry windows against the November JobSpeak report. Check both windows on the homepage and in the [scorecard](scorecard.md#public-market-indicators).
- [ ] The product and privacy owners must identify the licensed source, allowed uses, permitted fields and retention limit. Operations must then test restart, concurrent delivery and deletion in the authorised sandbox. The [offline tests](../tests/test_market_intake.py) use synthetic rows.

## Workspace deployment · 29 December

- [x] Install the standalone API wheel outside the checkout. Verify browser settings, four anonymous denials through Next.js and a failed readiness check without a database.
- [ ] Run the [staging checks](vercel_deployment.md#workspace-checks) against the approved site and API. Record both revisions and the result, then verify two real identities and revocation. No external deployment is implied by the package test.

## Posting capacity · 29 December

- [x] Check assigned and employer job lists with inline SQL. Verify gaps and excess joins separately, including a recruiter decision reflected in employer totals.
- [ ] Validate the [capacity summary](backend_integration.md#posting-capacity) with two staging tenants. Verify job references, current positions and joins against the approved visible records. Review original positions and transfers before defining historical fill rate.

## Demand exports · 29 December

- [x] Exercise missing UTC months, changes at constant totals and incomplete comparisons. Confirm the signed-in category controls recheck access with simulated identities.
- [ ] Run [category reconciliation](backend_integration.md#job-category-reports) against an approved staging tenant. Record the cost of refreshing the overview. Repeat after an assignment change and an external session expiry.

## Hiring report scope · 29 December

- [x] Verify the selection query against 48 combinations of role hints and grant flags. Check the overview and progression API with mocked sessions. Confirm the legacy dashboard omits recruiter affiliation measures.
- [ ] Deploy the [role-aware API](backend_integration.md#hiring-report-access) on approved staging before connecting the UI. Repeat [shared-link and revocation checks](team_access.md#check-a-shared-hiring-report) with real identities and record the result independently.

## Open jobs · 29 December

- [x] Reconcile [open job ages](backend_integration.md#open-job-age) and overview totals across five in-memory SQL scopes, including exact boundaries, reposts, expired jobs and over-capacity postings. Check the simulated period-end measure on all 365 days.
- [ ] Run the extended [rollback workflow](../benchmarks/qa_hiring.py) on an approved isolated target. Verify counts after a new posting and after the final join. Confirm assignment revocation on staging and measure query cost on representative data.

## Public market data · 28 December

- [x] Match [104 monthly sector observations and 63 location pairs](scorecard.md#public-market-indicators) to the November 2026 JobSpeak tables. Keep both series separate from signed-in application metrics.
- [ ] Have the evidence editor review any new edition and confirm permitted use before a commercial launch. Follow the [source and comparison checks](lifecycle_plan.md#operating-the-release).

## Isolated V031 verification · 28 December

- [x] Compare the [signed-in progression export](qa_v031.md#progression-export) to the fresh restricted API report. Cover five inline SQL cohorts and exercise blocked and mismatched downloads using browser fixtures.
- [ ] Repeat the export on an approved staging tenant after revoking an active assignment. Reconcile each remaining export against authorised SQL with the same cutoff.

- [x] Run the [browser-to-database workflow](qa_v031.md#browser-to-postgresql) with a simulated identity service, Next.js, FastAPI and restricted PostgreSQL. Verify ten role views, three denied requests, sign-out and fixture cleanup.

- [x] Verify [first application and first join per posting](qa_v031.md#hiring-speed-follow-up--28-december) in the recruiter and employer fixture. Exercise the 7, 14, 30 and 60 day deadlines.
- [ ] Review republication dates and historical stage coverage on a representative tenant. Define an opening identifier before reporting per-position fulfilment.

- [x] Apply and replay V001 through V031 on a fresh local cluster. Compare Studio to the catalog. Exercise 14 demo SQL files and seven rollback races. Verify recruiter revocation with the application login and signed local identities. [Evidence and limits](qa_v031.md).
- [ ] Repeat the signed access tests using external staging identities and a representative workspace. The archived scale data and recovery status are unchanged.

## Signed-in workflow review · 27 December

The API-backed website has ten role selections. Students can use candidate workflows and manage placement permissions on V027. Placement officers have a university report. Admin links preselect a view without granting permissions. See [team access links and report definitions](backend_integration.md#team-links-and-administrative-reports). Use the [quick rollback command](gate_review.md#quick-role-verification) before a real tenant demo.

- [x] Exercise all ten views with a simulated identity provider and API on a mobile viewport. The browser test covers a stale recruiter decision, a failed gig reservation, a successful retry, expired sourcing brief controls, currency switching, role links and hiring progression.
- [x] Build the public and API-backed variants. Check the public build has no private API rewrites.
- [x] Verify that the public Student and Placement officer samples agree after sharing and revoking. Check the authenticated UI with simulated API responses. [Release run for ab65ebd](https://github.com/sivatejasomisetty/Talentra/actions/runs/52141516378).
- [x] On the V031 demo including V027, run the placement rollback and contention checks. Verify stale requests, blocked readers, affiliation dates, expiry, and continued access for the assigned employer recruiter after university access ends.
- [ ] Run the V026 workflow verification on the original disposable QA machine. Verify access with actual provider identities, including a denied action for each role and role revocation during an active session.
- [x] Check ordered conversions, response coverage, date boundaries, first joins and zero-application postings in five read-only [embedded SQL cases](../backend/tests/progression-sql.cjs).
- [ ] Validate stage conversion, first changes and posting dates against recorded events for a representative workspace. Benchmark the history query over 10, 30, 90 and 365 days under the application role.
- [x] Add questionnaire authoring, candidate preview and audited recruiter review. Exercise all four answer formats with mocked browser traffic.
- [x] Execute the V028 workflow on an approved database. Check answer isolation across jobs, universities, blocked users and revoked recruiter assignments.
- [x] Run V029 on the approved V031 disposable target. Verify local release, cancellation after dispatch, provider replay, stale snapshots and simultaneous withdrawal.
- [ ] Exercise a signed sandbox response with a separate provider login.
- [x] Implement the gig decision views, capacity and currency reports, provider queue and reconciliation functions. Browser verification uses simulated responses.
- [ ] Confirm whether to instrument offer acceptance and employment retention separately before promising these metrics.

## Role demonstrations · 28 December

- [x] Link worker and employer samples. Verify schedule conflicts, cancellation, provider amounts, capacity and reset. [Release run for a1840a0](https://github.com/sivatejasomisetty/Talentra/actions/runs/52214496703).
- [x] Add current-stage counts and a seven-day filter to the assigned-job queue. Test invalid totals, stale decisions, stage updates and filtered pages with simulated traffic.
- [ ] Run the pipeline against a large authorized job. Check the same applicant under assigned, blocked and revoked recruiter access. Measure statement time, temporary disk usage and page latency under RLS.

## Verification update · 26 December

Use the [local operator command](gate_review.md) to collect evidence. The two-session rollback checks, licence limits, mart reconciliation, query plan comparison, storage sizes and scale checks are implemented. See the [28 December verification](qa_v031.md) for demo results. The benchmark still needs an updated report. The historical load is partial. Leave the benchmark read-only until the owner approves resumption.

## Before the hackathon demo

### Scale and recovery

- [x] [Reconcile the partial archive offline](database_handoff.md#offline-category-check). All 1,752 UTC counts matched the dashboard. The website separates measured synthetic job families, staffing categories and employment types from the seven-category simulation.
- [ ] Have one maintainer follow the [handoff guide](database_handoff.md) on an approved fresh destination. Record restore time, count checks, schema version, roles, RLS and API smoke results. The 3.1M archive passed digest and listing checks. It has zero final benchmark visibility grants.
- [ ] When approved, resume the original local benchmark after prefix verification. The last snapshot has 1M profiles, 100k jobs and 3.1M applications. Finish 1.9M applications and verify 1,000 grants. Regenerate all reports and take a new full backup.
- [x] Add a [paired Q05 comparison](gate_review.md#recruiter-job-counts) with result reconciliation, alternating runs and buffer summaries. Test the reporting logic with synthetic fixtures.
- [ ] Run the paired comparison on the benchmark laptop. Saved partial-run p95 was 73,051 ms over five runs. Inspect actual plans and repeat with representative sparse assignments and authenticated runtime access before selecting a query.
- [ ] Publish all 12 full-scale latency distributions, plans, table and index sizes and assumptions for extrapolating to 10M profiles, 1M jobs and 100M applications in [benchmark results](benchmark_results.md).

### Security and workflows

- [ ] Run the [V031 directory verification](gate_review.md#workspace-directory-rollout) with a real identity provider. Confirm that a stale option cannot open a revoked workspace and that large-list and authorization latency meet the agreed targets.

- [x] [Map the twelve historical V026 steps](qa_evidence.md) to setup, observations and assertions. The capture alone cannot prove current runtime access.
- [ ] Confirm actual runtime roles and cover any missing denials for cross-tenant access, unassigned recruiters, profile creation, blocking, consultant engagement and university grants.
- [ ] Verify gig function execution, restricted error logs, global audit visibility and append-only permissions as the runtime role. Capture independent concurrent sessions for gig capacity and overlap, wallet retries, subscription overlap and device limits.
- [x] Verify V030 country and contact constraints, owner-only edits, verification resets and concurrent creation on an approved disposable database. [Rollout](gate_review.md#private-phone-rollout).
- [ ] Confirm the reapplication policy with the product owner. The current API refuses another submission to the same job after withdrawal or rejection. No cooldown period has been agreed.

### API and demo

- [ ] Confirm the live database integration test runs. Configure the identity provider and verify individual logins, role boundaries, shared workspace links, logout and authenticated refresh against FastAPI.
- [ ] Choose an authoritative shared database and private API host. Deploy the [Next.js project](vercel_deployment.md) separately from ChartDB. Verify from a teammate's machine. Keep the public simulation, measured benchmark and private workspace distinct.
- [ ] Demonstrate a permitted action and a denied action. Reconcile visible totals with SQL for that actor. Count distinct people separately from applications.

### Documentation and judging

- [x] Generate the website's structural map from V001–V031 and the migration ledger. Show composite keys, row security and workflow paths. [Scope and checks](erd/README.md).

- [x] Separate current release evidence from the historical compliance report. The acceptance matrix parses as five fields per row and the presentation KPI register as eleven fields per row.
- [ ] Link live results to the exact database, revision and date. Keep those results separate from simulated release checks.
- [x] Rebuild the ChartDB diagram and dictionary from V001–V031. Compare all 343 ordered key pairs and 965 field names with Studio. [Generation guide](erd/README.md).
- [x] Link the [decision scorecard](scorecard.md) and [stakeholder guide](stakeholders.md) to the website and evidence review.
- [x] Compare V031 to the isolated QA catalog and check reserved identifiers.
- [ ] Review the generated nullability rationale, PII tags, reserved words, naming exceptions and diagram import. Confirm module ownership.
- [ ] Confirm missing KPI and recovery targets, the meaning of “minimum 7”, and outstanding policy decisions with organisers. Rehearse the 5–7 minute demo.

## Production follow-up

- [ ] Define mart refresh scheduling, freshness checks, event facts and reconciliation. V026 already defines an application fact and dimensions.
- [ ] If a more representative benchmark is needed, build a separate versioned seed with consistent event histories. Preserve existing measurements.
- [ ] Verify provider integrations for payments, KYC, notifications, gig fulfilment and resume storage. Establish backup retention, restore drills, monitoring and alerting.
