# Talentra release scorecard

**Decision — hold production sign-off.** The team can demonstrate the design and the saved synthetic benchmark from 22 Dec 2026 at 15:48 UTC. Authentication, current database permissions and recovery still require independent evidence.

[Stakeholder guide](stakeholders.md) · [Captured aggregates](../frontend/app/benchmark/results.json) · [Planning register](presentation/kpi_register.csv) · [Verification procedure](gate_review.md)

[Lifecycle plan](lifecycle_plan.md) · [Historical QA assessment](qa_evidence.md)

**Eight-phase DDD review** · See the [phase-gate scorecard](ddd/gate_scorecard.md),
[requirement docket](ddd/talentra-requirements.json), [stakeholder register](ddd/stakeholder_register.csv),
[competitor coverage](ddd/competitor_coverage.csv), and [NFR register](ddd/nfr_register.csv).
These are evidence-based working artifacts, not independent jury sign-off.

**28 Dec 2026 · [Isolated V031 verification](qa_v031.md).** All 31 migrations applied and replayed cleanly. The demo passed 14 SQL scripts and seven two-session rollback cases. A restricted API login using locally signed test identities lost recruiter access on the first request after role revocation. The scale figures below come from a separate capture.

**[Browser access test](../frontend/app/evidence/browser-qa.json) · 28 Dec 2026 at 18:08 UTC.** Ten role views opened and three unauthorized requests returned 403 through Next.js, FastAPI and PostgreSQL. Eight demo accounts used a simulated identity provider. External sign-in remains open.

**[Offline archive check](database_handoff.md#offline-category-check) · V024.** All 1,752 daily source and status counts matched. The dump contained 99 table data blocks. The [category extract](../frontend/app/studio/archive.json) reconciles by month, source and status. The [handoff inspection](../frontend/app/evidence/handoff.json) verified the first 3,100,000 consecutive application IDs and their expected job, profile and tenant. 70 tables had RLS enabled and 1 had forced RLS. The archive contains 0 of 1,000 expected placement grants. Restore time and restored permissions remain unverified.

## Public market indicators

The [industry comparison](../frontend/app/industry-trends.json) covers 52 industries and 676 monthly observations from [JobSpeak pages 8 and 9](https://www.infoedge.in/pdfs/News_Events_pdfs/Naukri-Jobspeak-November-2026.pdf#page=8). Each line shows percentage change from its own starting index. The gap compares unrounded changes in percentage points. [Compare software and hardware](https://talentraanalytics.vercel.app/?compare=Software&compare=Hardware&asOf=Nov+2026&from=Oct+2026#trends) and export the selected months with source links. The index measures hiring activity and cannot establish application volume or headcount.

The [homepage extract](../frontend/app/market.json) contains monthly index points from [Naukri JobSpeak, November 2026, page 8](https://www.infoedge.in/pdfs/News_Events_pdfs/Naukri-Jobspeak-November-2026.pdf#page=8). Compare each industry with itself. The publisher's combined October–November headline has a different denominator.

The [combined columns](../frontend/app/industry-periods.json) use the published two-month levels for both years. Compare 2026 to 2025 within each window. A change in direction is a reason to inspect the monthly history before making a hiring decision.

| Industry | Nov 2025 | Nov 2026 | Nov change | Oct–Nov 2025 | Oct–Nov 2026 | Oct–Nov change |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Consumer durables | 940 | 1,069 | +13.7% | 836.0 | 1,093.5 | +30.8% |
| Automotive | 1,306 | 1,303 | -0.2% | 1,186.0 | 1,379.0 | +16.3% |
| Banking and finance | 3,535 | 3,315 | -6.2% | 3,262.0 | 3,392.5 | +4.0% |
| Healthcare | 7,164 | 6,364 | -11.2% | 6,468.0 | 6,393.5 | -1.2% |
| Software | 3,565 | 3,091 | -13.3% | 3,266.0 | 3,105.0 | -4.9% |
| Hardware | 647 | 489 | -24.4% | 583.0 | 488.0 | -16.3% |
| Hospitality and travel | 2,268 | 1,681 | -25.9% | 2,057.0 | 1,750.5 | -14.9% |
| Education | 5,973 | 3,855 | -35.5% | 5,402.0 | 3,954.0 | -26.8% |

Across [the 63 location pairs](../frontend/app/cities.json), hiring activity rose in 31 and fell in 32 from October–November 2025 to October–November 2026. Each location counts once. The [city tables on pages 10–11](https://www.infoedge.in/pdfs/News_Events_pdfs/Naukri-Jobspeak-November-2026.pdf#page=10) include a separate November column that the comparison excludes. These index changes cannot establish a national hiring rate or a count of Talentra applications.

## Workspace deployment · 29 December

The [offline release check](../scripts/verify_release.py) installed the Python API wheel outside the checkout. The connected Next.js build returned matching browser settings and four anonymous denials through the API. Readiness correctly returned 503 with PostgreSQL disconnected. The [staging check](vercel_deployment.md#workspace-checks), external sign-in and tenant access review remain open.

## Posting capacity · 29 December

The [Top jobs view](backend_integration.md#posting-capacity) compares recorded positions with current visible joins. [Four inline scopes](../backend/tests/open-jobs-sql.cjs) cover assignment, tenant separation, ties and empty results. [Calculation tests](../frontend/job-capacity.test.mjs) keep excess joins separate from gaps. KPI 03, the historical fill rate, still lacks an original opening record per position. Confirm current role access and performance independently.

## Demand exports · 29 December

The [category tests](../frontend/category-series.test.mjs) cover calendar gaps, empty baselines, reassigned categories, future months and timestamp precision. The [browser fixture](../backend/tests/hiring.cjs) checks a filtered CSV and cancels output on changed counts, denied printing and a wrong role. These checks use simulated grants. [Fresh PostgreSQL reconciliation](backend_integration.md#job-category-reports) and a timed staging run remain open.

## Hiring role checks

The [selection query](../backend/tests/open-jobs-sql.cjs) passed 48 combinations of role requests and simulated grant flags. A recruiter view excludes workspace-wide affiliation measures. Repeat the [two-session check](team_access.md#check-a-shared-hiring-report) with current PostgreSQL grants and an external identity provider before accepting AC-004.

The [hiring overview](backend_integration.md#hiring-overview-and-monthly-activity) now issues two report statements for a recruiter and three for an administrator, including role selection. Five inline scopes cover tenant and job assignment filters, status history, job capacity and empty results. [Monthly activity tests](../frontend/monthly-outcomes.test.mjs) check the weighted joined share and empty periods. Restricted-role response time and temporary disk usage still need measurement.

## Open job age · KPI 11

The [Demand report](backend_integration.md#open-job-age) counts eligible open jobs older than 30 days. The [inline SQL checks](../backend/tests/open-jobs-sql.cjs) cover five scopes. The public illustration matches the daily closing inventory across 365 simulated snapshots. Runtime permissions and scale remain unverified for this measure.

## Synthetic PostgreSQL benchmark

| Measure | Observed | Reference | Interpretation |
| --- | ---: | ---: | --- |
| Profiles | 1,000,000 | 1,000,000 | 100.00% of the B60–B61 volume target |
| Jobs | 100,000 | 100,000 | 100.00% of the B60–B61 volume target |
| Applications | 3,100,000 | 5,000,000 | 62.00% of the B60–B61 volume target |
| Currently joined | 31,000 | 3,100,000 | 1.00% · Current application status only |
| Currently applied | 2,883,000 | 3,100,000 | 93.00% · Age and response time need timestamps |
| Currently rejected | 31,000 | 3,100,000 | 1.00% · Includes undecided applications in denominator |
| Invalid links | 0 | 0 | Candidate or tenant mismatch |
| Missing history | 0 | 0 | No status event at all |
| Unassigned jobs | 0 | 0 | No active team member |

The audit counts 1,000,000 distinct applicants. Application counts can exceed people. A zero defect count covers the named check only. Status totals reconcile to 3,100,000. Repeated or skipped stages require ordered events. A missing denominator produces an unavailable rate.

Across 12 saved queries, **Recruiter job counts** had the highest p95 at **73.051 seconds** from 5 measured runs. The tail estimate is close to the slowest observation. Compare plans under the same role and filters before changing an index.

**Design inventory through V031.** 106 tables including the migration ledger, 5 views, 309 foreign keys and 77 tables declaring row security. These counts come from the [migration map](../frontend/app/studio/map.json). Verify the deployed catalog separately.

## Hiring decisions to verify

Use [Progression](backend_integration.md#hiring-progression) on the signed-in site. The [embedded SQL cases](../backend/tests/progression-sql.cjs) provide repeatable checks. Confirm the same behavior under real workspace permissions before sign-off.

| Owner and measure | Check | Decision if the check fails |
| --- | --- | --- |
| Recruiter · conversions #1, #4, #6 | A reversed pair does not convert. A later valid pair counts once. | Review event order and skipped stages before comparing teams. |
| Hiring lead · first join per posting #2 | Start at publication. Include jobs old enough for each deadline. Keep the median over observed first joins separate. | Inspect publication dates, event coverage and recent postings. Do not infer that every opening was filled. |
| Hiring lead · first change #9 | Changed + waiting + unknown equals submissions. Exactly 168 hours stays outside the overdue count. | Investigate missing events and aging applications before claiming faster review. |
| Employer · applications per posting #10 | Count postings with zero responses. Exclude submissions before publication. | Check publication dates and reposts before changing sourcing spend. |

## Docket evidence by delivery phase

The supplied [docket](reference/Talentra-Database-Design-Hackathon-Docket.pdf) covers five phases on pages 7–11. Each range below identifies work and evidence to review. The labels are internal assessments. They award no jury points. The provided copy references Sections 8 and 10 without their full targets.

| Backlog | Work | Owner | Current evidence | Next acceptance step |
| --- | --- | --- | --- | --- |
| B1–B23 | Foundation | Team | [Design available](data_dictionary.md) | Review candidate ownership, shared keys, duplicate identities and profile field coverage. |
| B24–B35 | Administration, organisations and gigs | A | [Demo checks passed](qa_v031.md) | Verify competing applicants after commit and external fulfilment in a provider sandbox. |
| B36–B47 | Licences, sourcing and payments | B | [Partial demo coverage](qa_v031.md) | Verify settled payments, independent webhook replay and sourcing denials. |
| B48–B59 | Notifications, analytics and shared items | C + team | [Partial](analytics_showcase.md) | Define notification outcomes and event facts. Reconcile the mart and confirm missing Section 8 definitions. |
| B60–B64 | Scale and module fixtures | Team + A/B/C | [Partial](team_runbook.md) | Validate duplicate and multilingual fixtures, grants and all modules at the approved scale. |
| B65–B69 | Queries and data quality | Team + A/B/C | [Partial](../benchmarks/module_evidence.sql) | Retain ten plans, outputs and module results. Record data-standard violations separately. |
| B70–B74 | Performance and extrapolation | Team + A/B/C | [Partial](benchmark_results.md) | Compare equal workloads before and after indexing. Record hardware, row counts, cache effects and extrapolation. |
| B75–B79 | Security and audit | A/B/C + team | [Local access checks passed](qa_v031.md) | Test real identities against the same records after revocation. Verify sensitive-action audit coverage. |
| B80–B82 | Recovery and acceptance | Team | [Sign-off pending](database_handoff.md) | Time a fresh restore, compare counts, permissions and checksums, confirm RTO and obtain independent approval. |

## How to choose the next change

1. **Identify the decision and owner.** Record the affected person and the minimum permitted scope in the stakeholder guide.
2. **Specify the metric before coding.** Define a unit, numerator, denominator, exclusions, UTC cutoff, source and comparison period. Reject unknown data instead of silently counting it as zero.
3. **Record a baseline and hypothesis.** For recruiter counts, first verify representative results and assigned access. The working hypothesis is that avoidable scans increase latency. Inspect the plan before proposing a fix.
4. **Run the controlled comparison.** Hold role, filters, snapshot, hardware and warm-up policy constant. Record result equality, p50, p95, p99, buffers and the cost to writes. Reject performance improvements that change visibility or totals.
5. **Decide and monitor.** Attach commit, capture time, owner, evidence and rollback action to the decision log. Review after a new migration or permissions change. Stop release for a leaked row, broken ownership or failed recovery test.

## KPI planning inventory

**Metric 45 · Licence seat usage.** In the [workspace admin sample](https://talentraanalytics.vercel.app/login#join?role=tenant_admin), assign three seats, filter licences needing review and switch to billing. Active allocations rise from 22 to 25 across 30 seats. Four uncovered allocations remain visible. [SQL boundary checks](../backend/tests/collections-sql.cjs) cover period end and seat release. A successor period alone cannot verify a paid renewal or cancellation date.

**Metrics 37 and 44 · Net collections and refund rate.** Open the [billing sample](https://talentraanalytics.vercel.app/login#join?role=billing_admin) and simulate processing a second partial refund. INR collections fall from 12,250 to 11,750 and the refund rate rises from 2% to 6%. USD stays at 140. These are synthetic all-time totals. The [SQL cases](../backend/tests/collections-sql.cjs) check refund scope. Accounting recognition and provider settlement remain separate.

**Metric 33 · Gig fill time.** Compare [first acceptance and current roster](backend_integration.md#time-to-fill-a-gig) for single and multi-place requests in the administrator view. The [SQL fixture](../backend/tests/gig-outcomes-sql.cjs) covers replacements and reservation mismatches. Historical first full occupancy remains unknown after turnover.

**Metrics 31 and 34 · Shift completion and repeat workers.** The [outcome report](backend_integration.md#shift-completion-and-repeat-workers) uses scheduled end time. Review overdue shifts and provider matches alongside completions. Repeat worker counts are restricted to workspace administrators. The [fixture](../backend/tests/gig-outcomes-sql.cjs) checks both scope and arithmetic. Live provider reconciliation remains open.

**Metric 30 · Gig acceptance.** In the [synthetic worker sample](https://talentraanalytics.vercel.app/login#join?role=gig_worker), confirm a cancellation, apply for both remaining shifts and switch to the employer sample. Expand the records below the schedule to trace the earlier booking that changes the denominator. A cancellation releases capacity and retains the acceptance.

In a connected workspace, workers can open **My outcomes** and administrators can open **Gig outcomes**. The [SQL checks](../backend/tests/gig-outcomes-sql.cjs) exercise a cancelled assignment, workspace isolation, worker scope, missing assignments and the window boundary. Verify these [two routes](backend_integration.md) with independent signed-in users before release.

The presentation register contains 50 definitions. Its initial labels are 35 modelled, 3 partial and 12 gaps. They describe planning coverage, not production tests. Select a stakeholder in the website’s PostgreSQL scorecard to inspect a decision, denominator and failure case.

| Perspective | Modelled | Partial | Gap | Total |
| --- | ---: | ---: | ---: | ---: |
| Business | 10 | 2 | 5 | 17 |
| Financial | 5 | 0 | 3 | 8 |
| Non-financial | 12 | 0 | 1 | 13 |
| Operational | 8 | 1 | 3 | 12 |

## What the public explorer measures

The [simulation](../frontend/app/insights/catalog.json) differs from the planning register in name or formula for 14 of 50 metrics. Review these differences with the decision owner before interpreting the sample as a product specification. Matching labels alone cannot verify a calculation.

| KPI | Planning definition | Public example |
| --- | --- | --- |
| [1](https://talentraanalytics.vercel.app/insights?metric=1) | Stage conversion · Reached next stage ÷ reached this stage | Screen to shortlist · Shortlisted ÷ screened |
| [12](https://talentraanalytics.vercel.app/insights?metric=12) | New registrations · Candidate registrations per month | New registrations · Registrations in the selected period |
| [13](https://talentraanalytics.vercel.app/insights?metric=13) | Monthly active candidates · Candidates with activity in the month | Monthly active candidates · Distinct active candidates in the trailing 30 days |
| [14](https://talentraanalytics.vercel.app/insights?metric=14) | 30-day retention · New candidates active around day 30 ÷ new candidates | 30-day retention · Day 30 returns ÷ eligible registrations |
| [21](https://talentraanalytics.vercel.app/insights?metric=21) | New employers · Employers registered per month | New employers · Employer registrations in the selected period |
| [22](https://talentraanalytics.vercel.app/insights?metric=22) | Active employers · Employers posting or hiring in month | Active employers · Employers posting or hiring in the trailing 30 days |
| [31](https://talentraanalytics.vercel.app/insights?metric=31) | Gig completion rate · Completed ÷ assignments | Gig completion rate · Completed assignments ÷ assignments due |
| [35](https://talentraanalytics.vercel.app/insights?metric=35) | Favourite worker rehire rate · Gigs given to favourites ÷ accepted gigs | Favourite worker share · Gigs given to favourites ÷ accepted gigs |
| [37](https://talentraanalytics.vercel.app/insights?metric=37) | Net revenue · Payments − refunds | Net collections · Payments − refunds |
| [38](https://talentraanalytics.vercel.app/insights?metric=38) | Revenue per employer · Net revenue ÷ paying employers | Collections per employer · Trailing 30-day net collections ÷ paying employers |
| [40](https://talentraanalytics.vercel.app/insights?metric=40) | Credit usage · Credits spent per month | Credit usage · Credits spent in the selected period |
| [42](https://talentraanalytics.vercel.app/insights?metric=42) | Cancellation rate · Cancelled ÷ subscriptions active at period start | Cancellation rate · Cancellations in the trailing 30 days ÷ subscriptions at the start of that window |
| [46](https://talentraanalytics.vercel.app/insights?metric=46) | Device limit breaches · Blocked attempts per month | Device limit breaches · Blocked attempts in the selected period |
| [50](https://talentraanalytics.vercel.app/insights?metric=50) | Sync failure rate · Failed records ÷ records synced | Sync failure rate · Failed records ÷ attempted records |

## Release record

Record one line per decision with the UTC date, named reviewer, revision, target environment, source artifact, outcome and follow-up. Pending evidence stays open until reviewed. Never paste secrets or personal records.

| Review | Reviewer | Evidence required | Outcome |
| --- | --- | --- | --- |
| Schema | Database maintainer | Migrated catalog and runtime policy checks | Local V031 passed. Independent review pending |
| Access | Security reviewer | Allowed and denied role tests with a real identity provider | Pending |
| Recovery | Independent operator | Timed restore, integrity and permissions against agreed targets | Pending |
| Production | Product owner | Accepted business definitions and deployment smoke test | Pending |
