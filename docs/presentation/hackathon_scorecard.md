# Talentra | What to demo and how to prove it

For dated results and owners, see the [release scorecard](../scorecard.md), [stakeholder guide](../stakeholders.md) and [printable team review](Talentra-review.pdf). This presentation guide preserves the original planning labels.

**First demo question** — Which job category is losing qualified applicants, at what step, and what can a recruiter act on today?

[Interactive KPI explorer](kpi_explorer.html) · [All 50 definitions in CSV](kpi_register.csv) · [Audio transcript](presentation_transcript.md)

Open the HTML locally in a browser. It has no network dependencies. Filter by perspective, impact group, section, readiness or priority. Open any row for a definition and a testable rule. Export a selection for the teammate owning that work.

## What the reviewer actually requested

The recording is VID_20261223_131357_878.mp4, duration 04:20. At **02:03–02:33**, the reviewer suggests explicitly grouping metrics into business impact, finance, non-financial outcomes and operations. At **03:49–04:18**, he asks for filtering and sorting and gives examples of a specific range, one month, ten days and one year. At **02:43–02:50** the presenter says verification is underway. Around **03:15–03:31** she describes candidate analytics and acknowledges unfinished work.

The five-page guide is visible during screen sharing. The speakers do not read all fifty definitions aloud. The separate portal screenshot shows nine authenticated choices, guest access and an optional MFA prompt. These are design references. The supplied 12-page docket references Section 8 KPIs and Section 10 recovery targets but does not include the lists or numerical targets. Confirm them with the organisers. Do not count these fifty items as an official pass mark.

| Recording times | Screen evidence | Count |
|---|---|---:|
| 00:10 and 00:17 | Hiring pipeline, 1–11 | 11 |
| 00:24 and 01:03 | Candidates and search, 12–20 | 9 |
| 01:08 and 01:23 | Employers and sourcing, 21–29 | 9 |
| 01:28 and 01:38 | Gig work, 30–36 | 7 |
| 01:43 | Money, 37–44 | 8 |
| 01:48 and 01:53 | Platform and support, 45–50 | 6 |

At 00:30 the visible summary includes offer-to-join, 30-day retention, search-to-apply, gig acceptance and subscription renewal. Prepare all five. Distinguish the reviewer's four impact groups from the guide's six subject areas. The primary group, role, priority and readiness assigned to each row are our recommendations.

## One discrepancy worth demonstrating

At 02:49 the shared dashboard shows 109,603 shortlisted and 500,001 applications. That quotient is **21.92%**. At 02:50 the funnel shows **26%** of applied reaching shortlist. Both values could be valid, for example if one counts current status and the other counts everyone who ever reached the stage. The recording doesn't establish their definitions. In Talentra, show both labels, the numerator, denominator, date basis and cutoff in the drill-down. Never treat another team's numbers as our measurements.

A small acceptance fixture makes this easy to prove. Of 100 submissions, 40 reach shortlist, 20 attend interview, 8 receive offers, 6 accept and 5 join. If nobody leaves except by advancing, 20 are currently shortlisted. Show 20% currently shortlisted, 40% ever shortlisted, 40% interview-to-offer, 75% offer acceptance, 62.5% offer-to-join and 5% joined per submission. A repeated shortlist event must change none of these. A skipped step is an explicit exception. With zero offers display an unavailable rate.

## Dashboard inventory beyond the 50

| Time | Additional presentation views to consider |
|---|---|
| 02:06 and 03:35–03:38 | Job requirements, positions, recruiter assignments, skills and status event counts. Applications by job, source, month and status. Skills per job and over time. |
| 02:16–02:49 | From/to, city, industry, employment type, job category, status, Apply, Reset and last refresh. Candidate, employer, job, live posting, application, shortlist, interview, selected and gig-request counts. Successful payments, active subscriptions, monthly collections growth. |
| 02:50–03:01 | Response time, aged openings, consecutive stage conversion, monthly submissions and collections, collections by purpose, registrations, status mix, time in stage, employment types and top industries. |
| 03:18–03:20 | Candidate registration trend, last complete month, month-over-month change, distinct active applicants, application participation, submissions per applicant and top locations. |
| 03:21–03:23 | Recruiter assignments by month and organisation, verification decisions by kind, tax registrations, account changes, employer locations and branches. Keep individual assignments restricted. |
| 03:41–04:07 | Gig profiles, offerings, availability, requests, required skills and applications. Trend by month, primary city and verification status. Show the signed-in worker their own schedule. |

Use completed calendar months for growth. Show both periods and return unavailable when the prior value is zero. Participation is distinct applicants divided by the eligible candidate population in the same scope. Applications per applicant uses that same applicant count. Average time in stage uses ordered enter/exit pairs and reports still-open age separately. Define “selected” before adding it. The current application statuses have offered and joined but no independent selected or accepted event.

At 02:49 the page explicitly says revenue counts paid orders before refunds and follows only date filters. KPI 37 subtracts refunds. Keep **gross payments**, **processed refunds**, **net collections** and **recognized revenue** distinct. Never sum currencies, wallet deposits and subsequent credit spend as one monetary total.

## Implementation order

The 17 first-priority rows are a proposed work queue. Present a smaller set that can be proved end to end. A row tagged Model has a plausible schema source. Partial means a proxy exists. Gap means extra evidence or attribution is needed. None is a live-data certification.

1. **Recruiter and company walkthrough** · Start with 1, 4, 5, 6, 9 and 11. Compare Software and Hardware, locate a bottleneck, drill to assigned jobs with no response, then switch accounts and demonstrate denial. Add 2, 3 and 10 when openings, publication dates and capacity history are trustworthy.
2. **Candidate and gig walkthrough** · Demonstrate 14 and 18 with mature cohorts and explicit search attribution. Show 30 and 31 with one accepted gig, a conflict rejected atomically, and a verified completion. If attribution is missing, display unavailable.
3. **Finance and admin walkthrough** · Demonstrate 37, 41, 43 and 45 with a payment retry, one partial refund and an expiring licence. An order success proxy must be named as such. Match totals to the ledger and prove a recruiter cannot view billing.
4. **Remaining 33** · Use the Next filter to distribute work. Give each metric a named owner, source, refresh timestamp, authorised audience, zero-data test and reconciliation query. Never return seeded constants on a live route.

### Apply the reviewer’s filters consistently

- Use an explicit as-of time and timezone, with 10 rolling days, trailing calendar month, trailing calendar year and custom inclusive dates. State whether today is partial. Convert the UI end date to an exclusive next-day boundary. Compare equal windows and flag truncated history.
- Provide city, industry, employment type, discipline, staffing category, job, source and status where applicable. Only show authorised options. Industry describes an organisation. Software and Hardware are job disciplines. Permanent and apprentice are staffing categories. Never collapse these into one field.
- Apply filters server-side before aggregation and ranking. Support count, conversion, delay and change sorts, both directions, with stable ties. Always show sample size. Keep time trends chronological. Persist only non-sensitive filter choices. Re-authorise exports and linked views.
- Changing status must not redefine an offer cohort. Job filters should not silently alter unrelated payments. Mark ignored filters next to each affected card. Return an unavailable state for missing evidence, a real zero for measured absence and a distinct access-denied result for an unauthorised request.

## Permissions and proof

Use one identity with multiple memberships. Pick an authorised workspace and role after authentication. The selected view never assigns access. Use the existing membership and grant checks, transaction-local context, restricted runtime role and RLS. Role names here describe proposed audiences, not new database grants.

| Portal experience | Scope to prove |
|---|---|
| Candidate / Student | Own profile, consent, application history and next action. Student uses candidate identity with campus context. |
| Recruiter | Assigned jobs only. A second recruiter's job cannot contribute to counts, filters or exports. |
| Company / Employer | Employer admin within authorised organisation. Check organisation membership independently if the tenant has multiple companies. |
| Admin / Account admin | Tenant admin for membership and licences. Map billing to billing admin explicitly. Do not grant every account administrator financial access. |
| Super admin | Platform admin with scoped operations and aggregate monitoring. Sensitive access requires a time-bound audited exception. |
| Consultant | Only accepted engagements with candidate permission and block checks. |
| Placement officer | Only explicit, unexpired university visibility grants, with current consent and blocking. No duplicate application rows. |
| Gig worker | Own profile, assignments, schedule and ratings. Keep employer lists private. |
| Guest | Synthetic preview with no live credentials or unrestricted exports. |

Use provider-managed MFA for privileged access and verify actual enforcement. A checkbox or role selector proves no permission. The current [login guide](../login_and_metrics.md) documents preview identities and live gaps. The consultant, billing and platform views still need dedicated live dashboards.

## Where the repository stands

Static review at 587e526. No database connections or migrations were used. See [workspace analytics](../../backend/app/api/v1/analytics.py), [current dashboard](../../frontend/app/dashboard.jsx), [application mart](../../migrations/V026__private_application_mart.sql), [role definitions](../../migrations/V008__reference_data_and_roles.sql) and [team checklist](../remaining_tasks.md).

- The public hiring simulation has illustrative stages. The benchmark is a separate synthetic PostgreSQL capture. The public report has 30/90-day options, month, source and status. Extend it and the authorised API with the reviewer's range controls. Existing top-ten results cannot produce a new global ranking after client filtering.
- The API reports applications per visible job, active affiliations and median submission-to-first-join. These differ from applications per posted job, candidate registrations and posting-to-fill time. The live discipline breakdown currently estimates from titles. Prefer a reviewed job-family mapping and keep Unclassified.
- V026 stores application snapshots. Reconstruct transitions from ordered status events. A single current status cannot prove stage history. Validate timestamps and sequencing on a representative fixture. Seed more than a final status before claiming these conversion rates. Keep mart access private until role and block visibility are enforced.
- The saved benchmark has 1M profiles, 100k jobs and 3.1M applications. The supplied docket B60–B61 calls for 5M applications across the pipeline. Prove another 1.9M plus integrity and grant checks. At B62–B66 include other modules, negative cases, about twelve queries and ten execution plans.
- For B71–B74 capture before/after index evidence, justify application and notification partition decisions and project 10M profiles / 100M applications. Investigate Q05, previously about 73 seconds p95 on the partial run. For B75–B82 demonstrate scope denials, audit, PII controls, and a timed restore against the agreed target. Keep this evidence separate from the customer journey.

**Suggested close** · “Here is the same application counted once in the employer pipeline, visible to the university only through consent, and absent after access is revoked. Here are the SQL totals and the test that proves it.” Use this line only after the demonstration passes.
