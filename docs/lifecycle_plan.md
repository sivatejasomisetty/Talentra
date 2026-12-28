# Talentra delivery plan and review gates

Reference — Talencia Global, *The Data-Driven Development Lifecycle*, detailed playbook v1.0, October 2026, pp. 1–21. Reviewed 28 December 2026. The [hackathon scorecard](scorecard.md) tracks docket coverage. This plan tracks the separate development lifecycle. No phase has independent sign-off yet. A reviewer other than the author records the evidence, revision, environment and date in the [decision log](decision_log.md) before accepting a gate.

## Current product decision

Visitors should be able to explore hiring trends before choosing a workspace. Applicants need their own application history, recruiters need the queue for assigned jobs, and employers need their own conversion rates. None can infer a company's outcomes from national hiring activity. A public demonstration should work without a database and identify sample data before entry. The 3.1 million benchmark rows count synthetic applications. There is no basis for claiming that many users.

### Discovery and comparison

| Reference | Verified capability | Talentra decision | Priority |
| --- | --- | --- | --- |
| [Naukri JobSpeak, November 2026, pp. 7–8](https://www.infoedge.in/pdfs/News_Events_pdfs/Naukri-Jobspeak-November-2026.pdf) | Monthly industry indices from listings and recruiter searches | Compare monthly index movement within a sector. Keep the two-month festive comparison separate. | Must |
| [LinkedIn, October 2026](https://news.linkedin.com/2026/linkedin-data-shows-where-opportunity-is-emerging-as-work-changes) | Highlights year-over-year entry-level AI engineering hiring by country | Present a dated career signal alongside sector trends. Retain its own occupation, country and measure. | Should |
| [Greenhouse pipeline history](https://support.greenhouse.io/hc/en-us/articles/204636795-Pipeline-history-and-pass-through-rates-report) | Stage reporting is permission scoped and can include bypassed stages in totals | Show recorded milestones, unmatched later events and current status separately. Require actual event order. | Must |

These references document specific features. They cannot establish a competitor's full implementation, data quality or ranking. The LinkedIn people search connector does not supply a hiring feed. Only public aggregates are used. Individual profiles, CVs and recruiter searches are outside the ingestion scope.

### Data contracts and acceptance criteria

| Requirement and actor | Input and rule | Acceptance and measure |
| --- | --- | --- |
| REQ-EXPORT · Recruiter and employer | Recheck authorisation for the selected submission period. Render and export the same aggregate response. Preserve the exact UTC window. | AC-006 through AC-008 cover missing observations, workspace mismatches and revoked access. Compare stage counts, ordered conversion denominators and time-to-join deadlines in [five SQL cohorts](../backend/tests/progression-sql.cjs), the [browser fixture](../backend/tests/hiring.cjs) and [isolated demo](../scripts/verify_browser_qa.py). Verify representative staging tenants separately. |
| REQ-ARCHIVE · Database maintainer and analyst | Match the trusted synthetic archive to the published UTC capture before exposing job families. Keep the title mapping separate from staffing and employment type. | [TC-ARCHIVE](../tests/test_archive_audit.py) compares all daily source and status counts. The [website check](../frontend/evidence.test.mjs) withholds the breakdown after a source or status mismatch, even at an unchanged grand total. [Handoff evidence](database_handoff.md#offline-category-check) covers 1,752 of 1,752 counts. Recovery remains open. |
| REQ-BROWSER · All ten views | Each login resolves a subject before database access. The chosen view cannot grant privileges. | TC-BROWSER runs the [private site and API](../scripts/verify_browser_qa.py) against isolated PostgreSQL. [Recorded results](qa_v031.md#browser-to-postgresql) cover 10/10 expected views, 3/3 denied links and the return to the homepage. Repeat with an external provider before acceptance. |
| REQ-SPEED · Recruiter and employer | The unit is a visible job published in the reporting window. BR-SPEED measures the first application and first join from publication. Exclude submissions before publication and count each job once. | TC-SPEED verifies [SQL boundaries](../backend/tests/progression-sql.cjs), [rollback](../benchmarks/qa_hiring.py) and [display reconciliation](../frontend/progression.test.mjs). KPI-02 uses a first-join definition. Report the number of jobs eligible at each deadline. Per-position fulfilment remains open. |
| REQ-MKT · Candidate or employer | ENT-MKT is a monthly index by industry, owned by the evidence editor. BR-MKT uses 13 ordered monthly columns from Nov 2025 to Nov 2026. Drop the publisher's combined Oct–Nov columns. | TC-MKT verifies 8 selected industries × 13 months and rejects missing or duplicated rows. KPI-MKT = 100 × (last / first − 1), displayed to one decimal. No ranking by raw index size. |
| REQ-ENTRY · All ten [personas](stakeholders.md) | ENT-ROLE is a view preference. BR-ENTRY accepts a known role, preserves invitation links and relies on backend membership checks. | TC-ENTRY opens each role from home. KPI-ENTRY target is 10/10 correct selections, zero private requests from the public homepage. |
| REQ-DIRECTORY · Staff | ENT-MEMBERSHIP links an account and tenant. BR-DIRECTORY requires a current matching grant, active membership and active account and tenant. | TC-DIRECTORY covers the [predicate](../backend/tests/directory-sql.cjs), [API](../backend/tests/unit/test_workspaces.py), [UI](../backend/tests/hiring.cjs) and [rollback](../tests/workspace_directory.sql). KPI-DIRECTORY targets zero ID entries for a single eligible workspace and zero unrelated tenant disclosures. [Local V031 checks passed](qa_v031.md). External identity review remains open. |
| REQ-SCOPE · Hiring staff | ENT-APP is a job-owned application. BR-SCOPE requires authenticated permission, one tenant and current assignments. | TC-SCOPE exercises the identity callback and [workflow](../backend/tests/hiring.cjs). KPI-04 and KPI-09 use [event definitions](backend_integration.md#hiring-progression). Reconcile to SQL for each authorized scope before launch. |
| REQ-DEMO · Evaluator | ENT-SAMPLE is a generated scenario or a saved synthetic benchmark. BR-DEMO labels each source before it is used. | TC-DEMO verifies separate simulation and benchmark links. KPI-DEMO target is zero sample counts presented as customer records. |

For the homepage, require zero horizontal overflow from 320 to 1440 CSS pixels, all chart points keyboard reachable, and zero third-party requests before a source link is opened. These are proposed launch checks. Role frequency, latency budgets, availability and recovery targets require owner confirmation.

## Sequence and exit evidence

Work through the following in order. A failing check goes back to its numbered owner. Existing implementation is evidence for review, never automatic approval.

| Gate and accountable reviewer | Numbered work | Required evidence and open work |
| --- | --- | --- |
| G1 Discover · Product lead | 01 assign brief IDs, 02 map stakeholders, 03 classify competitor findings, 04 set numeric quality targets, 05 walk through each journey and exception | [Stakeholders](stakeholders.md), [acceptance matrix](acceptance_matrix.csv) and stories above. Confirm missing docket targets, frequency and exception coverage with owners. |
| G2 Model · Data steward | 06 catalogue entities, 07 type attributes, 08 enumerate states, 09 define relationships, 10 publish dictionary, 11 map constraints, 12 classify privacy | [Dictionary](data_dictionary.md), [ER model](erd/README.md) and [security model](security_model.md). Confirm retention and erasure rules per sensitive field. |
| G3 Prove · Database reviewer | 13 estimate distributions, 14 create known-answer examples, 15 reject invalid data, 16 map workflows to relations, 17 refine defects, 18 attach rules, 19 regenerate dictionary, 20 verify boundaries, 21 prove migrations | Exercise all transitions and negatives on an approved fresh database. Repeat the [V031 catalog check](qa_v031.md) in staging. Record projected skew and three-year assumptions. |
| G4 Platform · Operations | 22 map interfaces, 23 generate volume, 24 replay seeds, 25 reconcile intake, 26 automate data quality, 27 automate business rules, 28 measure nonfunctional targets | Validate the market extract separately. Confirm approved scale, repeatability, quarantined rows, concurrent sessions and [restore](database_handoff.md). |
| G5 Insight · Hiring lead | 29 assign KPI definitions and thresholds, 30 reconcile executive views to their source | [KPI inventory](presentation/kpi_register.csv). For each role reconcile the same rows and cutoff. Escalate missing events to step 17. |
| G6 Specify · Product owner | 31 prioritize stories, 32 agree product specification, 33 record unsupported fields, 34 generate ID links, 35 agree acceptance cases | Review sample and authenticated paths with all roles. Obtain sign-off on the full backlog, coverage and remaining gaps. |
| G7 Design · Engineering reviewer | 36 prototype journeys, 37 document decisions, 38 map components, 39 detail contracts, 40 define functional tests, 41 define integration and access tests | [Architecture](architecture.md) and [API](backend_integration.md). Review keyboard access, mobile layouts, timed-out identity flows, revoked assignments and empty responses. |
| G8 Release · Independent operator | 42 implement by story, 43 inspect changes, 44 regress defects, 45 rehearse deployment and rollback, 46 compare live outcomes with assumptions | [Verification](gate_review.md) and [deployment](vercel_deployment.md). Attach CI and dated live evidence. Reopen step 01 on a missed outcome or incident. |

## Operating the release

1. Evidence editor downloads the named public PDF and checks page 8 against the selected sectors. Run `python scripts/market_extract.py <pdf> --check` with PyMuPDF installed. A malformed or changed source fails the comparison. Hold the previous dated release pending review. For a new edition update source, dates, headers and known answers together.
2. Product reviewer opens the homepage, chooses hardware and checks November 2026 against November 2025. The two-month year-over-year value printed by the publisher answers a different question. Review LinkedIn's AI figure separately.
3. Access reviewer chooses a role and checks the destination. In public mode verify sample labelling. In private staging sign in with a real provider, open a permitted workspace, then verify an unassigned workspace is denied without showing stale figures.
4. Release operator runs `python scripts/verify_release.py`, checks [open items](remaining_tasks.md) and compares results on a teammate's device. To roll back, restore the previous verified web build. This navigation change requires no database migration.
5. Record accepted and rejected observations in the decision log. A working demo cannot substitute for verification under tenant permissions.
