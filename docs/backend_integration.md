# Backend integration contract

## Authentication and tenant context

The API owns external authentication. It must verify the token (signature, issuer, audience, expiry and any required claims), resolve the local `identity.user_account.id`, validate an active tenant membership or the candidate's permitted public marketplace path, and only then set transaction-local DB context.

Never accept `user_account_id`, `tenant_id`, role names or `candidate_profile_id` from the browser as authorization proof. They may be request selectors, but the backend must independently verify access from the authenticated session and database.

## Example Python / psycopg 3 transaction

```python
from uuid import UUID
import psycopg


def list_assigned_jobs(
    dsn: str,
    verified_user_id: UUID,  # obtained from server-side token verification
    authorized_tenant_id: UUID,  # validated by the API
) -> list[dict]:
    with psycopg.connect(dsn) as conn:
        with conn.transaction():
            # set_request_context uses set_config(..., true), so it is transaction-local.
            conn.execute(
                "SELECT security.set_request_context(%s, %s)",
                (verified_user_id, authorized_tenant_id),
            )
            rows = conn.execute(
                """
                SELECT j.id, j.public_id, j.title, j.job_status_key, j.published_at
                FROM recruitment.job_requirement AS j
                WHERE j.tenant_id = %s
                ORDER BY j.published_at DESC NULLS LAST
                LIMIT 50
                """,
                (authorized_tenant_id,),
            ).fetchall()
            return [
                {"id": str(r[0]), "public_id": r[1], "title": r[2], "status": r[3], "published_at": r[4]}
                for r in rows
            ]
```

The above uses a parameterized query; it assumes the API has already authenticated the user and authorized the selected tenant. The API should connect with `talentra_app`, not with the Neon project-owner credential.

## Suggested API boundaries

| Use case | Database operations / function | Authorization source |
|---|---|---|
| Candidate profile create/update | `profile.candidate_profile` + profile child tables | Candidate self RLS + narrow column grants |
| Public job search | Published `recruitment.job_requirement` | Candidate account and published status |
| Apply to a job | Insert `recruitment.application` | Candidate owns profile; job published; no employer block |
| Recruiter pipeline | `recruitment.application` join job | Active `job_team_member` or employer admin |
| University placement view | `application_visibility_grant` + application | Active university role, student affiliation, placement profile consent, application grant and block checks |
| Candidate grants application visibility | `recruitment.grant_application_visibility()` | Function checks candidate owns application and active university affiliation |
| Consultant acceptance | `sourcing.respond_to_engagement()` | Invite recipient only; job still open to consultants |
| Consultant submits a candidate | Insert `sourcing.sourced_candidate` | Accepted engagement trigger and block checks |
| Accept gig application | `gig.accept_gig_application()` | Tenant/employer admin, actor context, capacity and time overlap constraints |
| Debit wallet | `billing.debit_wallet()` | Tenant admin, billing admin or allowed recruiter; idempotency key/hash |
| Credit wallet | Verified payment callback via restricted service path | Verify provider signature and final payment state before the database credit operation |
| Allocate licence seat | `licensing.allocate_seat()` | Tenant/billing admin; function locks licence and checks seat cap |
| Open device session | `licensing.open_user_session()` | Authenticated session flow; licence, seat and device cap |
| Send notification | Insert notification request / outbox row | API writes; worker sends and updates delivery status |

## Outbox pattern for external integrations

For an operation that changes Talentra state and must notify a provider, write the business record and `integration.outbox_event` in the same transaction. A worker claims pending rows with `FOR UPDATE SKIP LOCKED`, sends the request with a provider idempotency key, then updates delivery state and retry time. Do not hold a database transaction open while making a slow network call. Store a redacted payload/reference and a hash; do not store raw identity documents or payment-card data in the outbox.

## Important implementation gap

The SQL starter establishes several table and function boundaries, but it does not include a complete backend service, JWT verifier, request validation, signed webhook receiver, worker loop, object-storage integration or provider-specific SDK integration. Those must be implemented and tested in application code before any real user or payment data is used.

## Signed-in marketplace

In an API-backed build, a workspace administrator can include an active consultant when publishing a job. The posting, recruiter assignment, sourcing request, invitation and audit entries share a transaction. The brief uses the job title, position count and application deadline. The consultant opens the employer workspace, reviews their own invitations and responds once. Acceptance rechecks publication and deadline. It grants no general candidate search or profile access.

Workspace and employer administrators open **Manage gigs and assignments** to post for a verified employer, review eligible workers and confirm a reservation. They see the total pending count even when some applicants are ineligible. Gig workers open the employer workspace directly using their active personal worker profile. This scope is limited to open requests, personal applications and assignments. Overlap checks include the worker's commitments elsewhere without returning those details. The database acceptance function serializes capacity and enforces the worker exclusion constraint. Adjacent shifts are allowed.

The worker sees amounts supplied by the external fulfilment provider. Missing totals remain absent, and an actual zero is shown. A filled request can be hidden by RLS, so the application reference and assigned times remain visible even if its title is unavailable. V029 keeps the worker's own title visible after the shift fills. The UI cannot submit provider snapshots or write payments.

Run `node backend/tests/hiring.cjs` with the API-mode Next dev server listening on loopback port 3184 for simulated browser flows. The local field report's hiring check also calls the handlers under the runtime role on the disposable demo fixture and rolls back. A browser fixture pass alone does not verify PostgreSQL.

## Team links and administrative reports

Open **Share workspace access links** on an authenticated workspace or employer admin dashboard. Pick the recipient's role and copy the link. Its fragment contains a workspace identifier and a suggested view. The recipient signs in individually and the backend checks the actor again. A link cannot provision an account, add a member or change role grants. Platform checks require a separate platform administrator sign-in.

| Report | Authorized actors | How to interpret it |
|---|---|---|
| `GET /api/v1/billing` | Workspace or billing administrator | Reconcile the current wallet balance with signed ledger amounts per currency. Bars show counts by status for each document type. Totals include all recorded dates. Never add invoices to payment orders or refunds. |
| Net collections and refund rate | Same as billing | Group processed refunds by order before summing successful order amounts. Subtract processed refunds and divide their amount by gross collections for the refund rate. Suppress results for mismatched totals, mixed currencies on an order, refunds against unpaid orders, repeated non-null provider references within an order, excessive refunds or invalid dates. Without provider references, distinct refund rows cannot establish distinct external transactions. |
| Licence usage in billing | Same as billing | Occupied seats include allocations at or before the snapshot whose release is absent or later. An active period includes its start and excludes its end. No period means that an active licence status alone cannot establish current coverage. |
| Capacity and review | Same as billing | Divide total occupied seats on active licences by their total seat limit. Sum available places separately across covered active licences, flooring each licence at zero. Show allocations above each limit and allocations without current coverage independently. These groups may overlap. A review flag never changes an allocation. |
| `GET /api/v1/platform/checks` | Platform administrator | Checks read-only transaction settings, runtime privileges, row security and ownership for ten named relations. Three history tables also get direct mutation privilege checks. It never opens emergency access. This sample cannot establish every policy's correctness. |

Use `python -m pytest -q` in `backend` for the route tests. The browser suite uses a mock issuer, mocked responses and a page-local clipboard. Verify against actual OIDC accounts and restricted PostgreSQL before using with client data.

## Student and university access

The authenticated placement view uses `GET /api/v1/campus/overview` with the university workspace. Counts cover currently shared applications, distinct students, distinct employer workspaces and students with at least one current join. Drive assessments are separate. A 403 means the caller lacks access. An authorized report can have zero applications and still contain drives.

With V027, `GET /api/v1/campus/me` returns the signed-in student's university links. For each mutation send the university ID in `X-Tenant-Id`. Keep the employer ID for job discovery and applications. Preserve the exact timestamp string from the permissions response, including fractional seconds.

| Action | Endpoint | JSON fields |
| --- | --- | --- |
| Share one application | `POST /api/v1/campus/share/{application_id}` | `days` of 7, 30 or 90 plus `grant_id` and `granted_at` from the link. Send both grant fields as null for a new permission. |
| End all placement sharing with this university | `POST /api/v1/campus/revoke/{grant_id}` | `granted_at` from that grant |

Reload permissions after a 409. Require the student to review the new state before retrying. The controls return 503 when the migration is missing. The public walkthrough uses a separate in-memory sample.

## Workspace directory

On an API-backed deployment the identity callback first resolves the signed-in person. Without an explicit workspace link, six staff views call `GET /api/v1/me/workspaces?role=recruiter` with the bearer header and **no tenant header**. Supported role codes are `recruiter`, `tenant_admin`, `employer_admin`, `placement_officer`, `consultant` and `billing_admin`. Personal candidates, students, gig workers and platform administrators use their existing flows. This endpoint never lists employers by public name, email or another person's ID.

| Result | Browser action |
| --- | --- |
| One matching grant | Open the named workspace and request the selected service under that workspace ID. |
| Multiple matches | Require a selection. Show a short ID suffix to distinguish repeated names. Changing workspace clears the previous data. |
| No matches | Show an empty state and a way to recheck access. An explicit ID still requires separate authorization. |
| Database predates V031 | The API returns `available=false` and an empty list. Use the existing invitation or workspace ID. |
| Failure or invalid response | Withhold options and offer a retry. The browser limits directory requests to 12 seconds and overview requests to 30 seconds. |
| Invitation or shared report | Honour the supplied target directly. A denial must never default to another workspace. |

The response is uncached and projects only `available` and a sorted `workspaces` array of `id` and `tenant_name`. Invalid role values return 422. Missing credentials return 401. A selected tenant context cannot list personal memberships. The directory uses exact role matches. A tenant admin using a delegated view may still use the original authorized invitation. A listed workspace does not grant job visibility or campus consent. Each follow-up request independently checks the active account, workspace, permissions and resource policies.

## Hiring report access

Deploy the API before the connected website. The website sends the selected role on every hiring overview, progression and export refresh. It checks both the returned tenant and `report_role` before rendering. A missing or mismatched role fails the check, including during a rolling upgrade from an older API.

| Selected role | Allowed report |
| --- | --- |
| `recruiter` | Assigned jobs only. The API skips tenant affiliation queries, sets `metrics.registered_candidates` to null and returns an empty `registrations_by_month`. Hide both measures. |
| `employer_admin` or `tenant_admin` | Jobs in the selected workspace under its existing policies. The requested grant must be active. |
| `placement_officer` | Use the separately authorised campus overview. A placement grant alone cannot open a hiring report. |

Request `GET /api/v1/analytics/overview?role=recruiter` or `GET /api/v1/analytics/progression?days=90&role=recruiter` using the existing authentication and tenant headers. An unsupported value returns 422. A missing grant returns 403 even when the same person has a different active grant. Older callers that omit the parameter select the first active hiring role in this order — recruiter, employer admin, tenant admin. The legacy dashboard uses this default.

If a pipeline disappears or a recruiter request returns 401 or 403, discard the job queue, analytics and workspace choices. A persisted browser history restore returns to sign-in. A loaded snapshot can remain visible until another access check or expiry. Revocation does not retract files already downloaded. Repeat the checks with a multi-role account in two staging sessions before sign-off.

## Hiring overview and monthly activity

In **Sources**, choose all submissions or the last 30 days. The source comparison keeps the same authorized population when a channel is highlighted. The simulation uses its selected dates and includes all statuses even when a status filter is active. The uniform benchmark omits this comparison because the seed links source and outcome.

| Measure | Numerator | Denominator |
| --- | --- | --- |
| Joined rate | Applications currently marked joined in one source | Applications in that source |
| Application share | Applications in one source | Applications across visible sources |
| Share of joins | Applications currently marked joined in one source | Applications currently marked joined across visible sources |

The vertical marker uses total joined divided by total applications. A source with applications and no joins has a zero joined rate. If there are no joins anywhere, every share of joins is unavailable. Recent applications have had less time to progress. These figures count applications and cannot establish causal channel performance or unique people hired.

The staff overview runs in the existing read-only, repeatable-read request transaction. After the role check, a single statement selects visible jobs and their visible applications. Each posting is counted once, including jobs with zero visible applications. The same counts feed open job age, current capacity and the top ten list. The statement also groups visible events by application before calculating missing history and the median time to first join. Events before submission or after the snapshot are excluded. Only the aggregate results leave PostgreSQL.

At revision `7a4a4cc` the overview handler issued 14 statements for a recruiter and 16 for an administrator, including the role query and excluding authentication and context setup. It now issues two and three respectively. The third query counts permitted active affiliations and their creation months. A recruiter request never executes it. Materialized rows are local to one SQL statement. No report cache survives a change of workspace or assignment.

In **Activity**, select a submission month to see how many applications are currently marked joined. The percentage divides joined applications by all submissions in that UTC month. The overall line divides summed counts across the displayed months. A gap means no submissions, while a zero means submissions exist with no current joins. Recent cohorts have less follow-up. The chart does not measure unique hires or the month of the joining event. The public simulation uses the same arithmetic on generated data and keeps the denominator across all statuses when a status is selected.

### Verification and performance

Run `node backend/tests/open-jobs-sql.cjs` with backend dependencies installed. The test executes PostgreSQL queries on read-only inline fixtures. It substitutes assignment and role flags for policy functions. Check the chart with `node --test frontend/monthly-outcomes.test.mjs`. Run `python scripts/verify_release.py` for both website modes.

Before sign-off, measure the same approved tenant and role on both API revisions with ingestion idle. Compare every aggregate at the same cutoff, including empty jobs, revoked assignments, and roles with sparse and dense assignments. Inspect temporary blocks for the materialized application set and history grouping. Capture response time and execution plans under the restricted runtime role. The reduction in statement count cannot establish latency or close the separate [Q05 experiment](gate_review.md#recruiter-job-counts).

## Open job age

Signed-in recruiters and employer or tenant administrators open **Demand**. The existing `GET /api/v1/analytics/overview` includes `open_job_age` alongside the all-time metrics. It uses the overview cutoff, tenant and job assignments. The response contains counts only. A placement-only role lacks this measure. An older API or a null field displays an unavailable message.

The unit is a visible, undeleted posting. Start with published jobs. Exclude the following in order, counting each job once.

1. No publication time recorded.
2. Publication time after the report cutoff.
3. Application deadline before the cutoff. A null deadline is unlimited.
4. Current joined applications equal the number of positions.
5. Current joined applications exceed positions. Investigate the records before advertising capacity.

The remaining jobs are open. Count each in exactly one age band using elapsed 24-hour periods. At 720 hours a job belongs in the group up to 30 days. Only after 720 hours does it enter the KPI 11 numerator. No open jobs means no rate. The 7, 60 and 90 day settings are exploratory. They do not change the fixed KPI or the export in the sample explorer.

Capacity counts currently joined applications submitted by the cutoff, including applications before a repost. Interest counts any submission from the recorded publication through the cutoff, including later withdrawals. Neither measure establishes unique people, separate opening identities or historical vacancy counts. The signed-in report only has a current snapshot. The public [sample](https://talentraanalytics.vercel.app/insights?metric=11) replays simulated postings and closures to illustrate how the stock changes over time.

Run `node backend/tests/open-jobs-sql.cjs` for five read-only inline scopes and `node --test frontend/job-age.test.mjs` for count checks and period-end reconciliation. The fixtures replace role functions and cannot validate real grants. On approved staging compare the API to assigned jobs as a recruiter and then as an employer. Revoke an assignment and refresh. Confirm the posting leaves only the recruiter's report. Run a representative execution plan before accepting the extra per-job aggregation at scale.

## Posting capacity

Deploy the API before connecting the upgraded frontend. Each entry in `top_jobs_by_applications` now requires the job's public `reference` and positive integer `positions`. A missing, blank or duplicate reference or an invalid position count fails report validation. The endpoint returns up to ten visible, undeleted postings, ordered by submission count, title and public reference. Recruiter assignment, tenant, visibility and cutoff predicates apply before ranking. Ties retain separate rows and jobs with no submissions can still appear.

**Top jobs** lets the viewer sort the returned rows and filter by title, city, reference or capacity gap. Each filter recalculates the displayed totals. For each posting compare visible currently joined applications with the current position count. Covered positions equal the smaller count. A positive difference between positions and joins is the gap. Extra joins appear separately. For two jobs with one position each, two joins on the first and none on the second produce one covered position, one gap and one excess join.

This is a limited snapshot. Closed or expired postings can have a gap. The result cannot establish remaining vacancies, workplace-wide staffing or the historical fill rate for KPI 03. That measure still requires frozen opening records and a per-opening join link. Verify live permissions and query cost before production use.

## Job category reports

In **Demand**, select a job family and a UTC submission month. The API infers one family per visible job from its current title. An unmatched title stays in Unclassified. A title edit can reclassify old submissions. Do not interpret these labels as employer industries or JobSpeak sectors.

The trend displays up to twelve consecutive calendar months. Earlier months remain available in the selector. All months covers the full reporting interval. From the earliest visible submission through the snapshot month, each missing family and month pair contributes zero. Each month counts applications, including repeat applicants across jobs. The joined rate uses current joined status among those submissions. It does not measure joins that occurred that month. Share uses all submissions in the selected period. A zero denominator has no rate. Change uses the previous calendar month for the same family and metric. The chart suppresses percentage comparisons for a partial month or a zero baseline.

The signed-in CSV and print buttons refetch the overview for the selected role and tenant without caching. A changed family, submission count, joined count or reporting month cancels output and resets filters for review. A failed request or a mismatched tenant or role clears the report. The CSV includes aggregate counts for the selected cells, report role and refreshed UTC cutoff. It omits workspace identifiers and individual records. The print view excludes the application queue. These checks cover in-product actions. They cannot recall a saved copy or control browser screenshots.

Use [the category checks](../frontend/category-series.test.mjs) and [browser scenarios](../backend/tests/hiring.cjs) for regression testing. On approved staging compare exported counts to the fresh response using [the browser QA script](../scripts/verify_browser_qa.py), then repeat after revoking an assignment. Measure the cost of the fresh overview at representative volume.

## Hiring progression

**Refresh and export CSV** requests a new authorised snapshot for the selected period. The chart and download use the same response. A missing permission clears the workspace report. An invalid tenant, inconsistent counts, a timeout or an interrupted request produces no file. Refetching can change a rolling cohort, so compare values at the exact UTC cutoff in the file.

The export contains aggregate counts, rates, elapsed hours, inclusion rules and denominators. It excludes tenant identifiers, account data and individual applications. Treat the downloaded aggregate as workspace data. The file includes all stages and deadlines regardless of which chart bar is selected. A blank value has a reason in the Note column. An observed zero stays numeric. When every submission lacks recorded history, the report withholds arrival rates and still displays current status. With partial history, arrival percentages use all submissions and represent recorded minima.

In a signed-in hiring report, select **Progression** to request a window for the [selected role](#hiring-report-access). The report reads only the selected workspace's visible jobs and applications. The same assignment restrictions apply as on the overview. The clock is the PostgreSQL transaction timestamp. Each day spans 24 hours. The default view covers 90 days, with 10, 30 and 365 day alternatives.

- The denominator is submissions in the selected window. A person who applied to two jobs contributes two applications.
- Each submission contributes one current status. Each recorded stage counts at most once per application from submission through the snapshot. Stage totals can overlap. Overview and progression both exclude future submissions and history outside the submission-to-snapshot interval.
- Order events by timestamp and then event ID. Count one conversion if any source event precedes a target event on that application. Divide by distinct applications reaching the source. If no source precedes any target, the target counts as unpaired. Zero denominators display as unavailable.
- **Stage conversion** shows the same applications on two scales. **Conversion rate** normalizes each row to its starting count. **Application counts** scales all rows to the largest starting count. The solid segment counts conversions. The striped segment subtracts conversions from starting applications. It can include open cases, skipped steps, exits and incomplete history. The CSV separates this remainder from unpaired target events. For example, eight offers, five recorded joins and four ordered matches give 50% conversion, four offers without a matching join and one unpaired join. An offer acceptance rate requires a separate acceptance event.
- `response` measures the first recorded transition from a known different status. Withdrawals count. Initial states and unchanged states do not. Report median elapsed hours among changed applications. Waiting requires a recorded applied event, current applied status and no change. Overdue means strictly more than 168 hours. Subtract changed and waiting from submitted for unknowns. Missing history is one possible cause. This measure cannot establish a human reply.
- `postings` includes visible non-draft jobs whose recorded publication falls in the window, even if now closed. Count submissions from publication through the snapshot. Divide by all those postings, retaining jobs with no submissions. A missing publication date excludes a job. A republished job may lack its original timestamp. The separate overview divides lifetime visible submissions by all visible jobs including drafts.
- `speed` uses the same postings. For each job take its earliest eligible application and the earliest recorded joined event across those eligible applications. Each event must fall between submission and the snapshot. Use elapsed hours from publication for both clocks. Calculate medians separately over jobs reaching each milestone. An absent observation returns null. A simultaneous event returns zero.
- At 7, 14, 30 and 60 elapsed days, count only postings that have reached that age. Include a milestone at the exact cutoff. A job with a join on day 3 at age 5 contributes to the observed median but cannot contribute to the day 7 rate yet. A job with four positions and three joins counts once. This measures time to a first recorded join. Complete staffing and filled position rates require a separate opening ledger.
- These are observed outcomes as of the snapshot. Recently submitted applications may still advance. The data model records an offer and a join. It cannot establish offer acceptance or employee retention without additional events.

The saved public benchmark contains current status counts. Reconstructing previous stages from those counts would be unreliable. The full progression view is available on the API-backed site. Deploy the API with `speed` before enabling the updated private site. The browser withholds an incomplete or inconsistent response. In the public recruiter sample, **Hiring speed** uses two generated job histories independent of the benchmark. A new sample join is recorded at the sample clock. A later join on the same posting cannot replace its first join.

Run `node backend/tests/progression-sql.cjs` after installing backend Python and npm dependencies. It runs the report as a read-only SELECT in memory with inline relations. It substitutes assignment flags for membership checks. The [rollback workflow](../benchmarks/qa_hiring.py) checks the deltas after real workflow actions on an approved QA database. Only the latter exercises database permissions and triggers.

## Screening answers

Job details include the job's stored questionnaires in display order. Candidates and students can provide text, yes/no, single-choice and multiple-choice responses. The API uses the form definition read by the application insert statement. The application, status events, answers, options and submission audit share a transaction. Failure rolls them back together.

The working interpretation of a required section is that it needs at least one answer. Individually required questions always need a response. A negative boolean is a valid response. Text is trimmed and limited to 3,000 characters. The API accepts up to 100 answered questions and 100 selections per question. It rejects unsupported types, duplicate submissions for one question, foreign question or option identifiers and mismatched input types. Answers are excluded from the submission receipt.

On V028, `POST /api/v1/employer/jobs` accepts an optional `questions` array. Each entry supplies a distinct `prompt`, a `type` of `text`, `boolean`, `single_choice` or `multiple_choice`, a boolean `required` flag and an optional `options` array. The publication limit is 20 questions. Choice questions require 2 to 20 distinct labels. Other formats take no options. Prompts and labels are trimmed and limited to 500 characters. Order in the payload determines display order. The recruiter assignment, form, optional consultant invitation and audit entries commit with the job. Publication returns a 503 if screening support is missing and a 409 if the form cannot be attached. The editor preserves the draft after an error.

Use `POST /api/v1/recruiter/jobs/{job_id}/applications/{application_id}/review` with the current `row_version` to open private answers. The API rechecks assignment, organisation membership, candidate permissions, blocking and application state. A 409 requires a queue refresh. Successful reviews record an audit event and return the cover note and submitted answers in form order. The list endpoint omits this content. The UI hides responses after two minutes. Closing the view and reopening it performs another authorization check.

The browser test exercises all four types using mock API responses. The V028 workflow in `benchmarks/qa_hiring.py` checks a real posting and submission under the restricted role with rollback. It still needs an approved live run.

## Recruiter pipeline

`GET /api/v1/recruiter/jobs/{job_id}/pipeline?focus=all&offset=0` returns the visible job total, counts by current stage, an aged subset, the selected page and its workspace, job, offset, filter and statement time. Use the existing staff session and workspace header. The original applications list remains available. The report and list share the same job membership, recruiter, profile, grant and blocking predicates. An inaccessible job returns 404. A permitted job with no visible applications returns zero and an empty list.

The report groups one job in one database statement before paging. A stage filter narrows the returned rows. The `aged` filter selects applications currently in Applied with a submission timestamp at least 168 hours before the statement. It does not establish how long a record spent in the stage. The page limit is 25 with descending submission time and application ID as a tiebreaker. Changing filters resets pagination. The UI refuses mismatched identities, inconsistent stage totals and invalid pages.

The full-tenant Q05 benchmark ranks jobs by volume. It cannot establish the latency of this assigned-job report. Measure large single-job cohorts under runtime RLS before setting a response-time target.

## Gig decisions and provider earnings

In the authenticated website, **Gig worker** opens the employer workspace and selects **My applications**. A pending application can be withdrawn once. A future reservation has a separate cancellation control. Each request takes an empty JSON object. The API derives the actor and workspace from the authenticated session. A second submission to the same gig remains unavailable after withdrawal.

| Action under /api/v1 | Result |
| --- | --- |
| POST /employer/gigs/{gig}/applications/{application}/reject | A workspace or employer administrator rejects a pending application for that gig. A filled shift can still have pending applicants. Acceptance requires an open slot. |
| POST /gigs/applications/{application}/withdraw | Only the worker can withdraw. A previously accepted application returns a conflict. |
| POST /gigs/applications/{application}/cancel | The worker releases an undispatched reservation immediately. Once dispatch begins the response is cancellation_pending until the provider decides. |
| GET /gigs/earnings | One row per currency, for this worker and workspace across all reconciled assignments. Each field has an observation count. |
| GET /gigs/outcomes | **My outcomes** covers the active worker's submissions in the selected workspace. |
| GET /employer/gigs/outcomes | **Gig outcomes** covers the whole workspace for tenant and employer administrators. |

Both outcome routes accept `days` from 1 to 365 (default 90). Each returns one aggregate row for applications submitted between the transaction timestamp minus that many 24-hour intervals and the timestamp itself, inclusive. The window applies to submissions. Assignment status is current at the snapshot. A pending cancellation stays accepted until resolved. A confirmed cancellation counts in both accepted and cancelled, with cancelled divided by accepted. The four application counts must reconcile to all submissions. Suppress the chart for mismatched assignments, inconsistent status or invalid assignment dates. See the [inline SQL cases](../backend/tests/gig-outcomes-sql.cjs).

Decisions require V029. Earlier schemas hide the controls and return 503 for those POST routes. A stale or inaccessible decision returns 409. Refresh after a conflict or connection loss. A pending cancellation still counts toward occupancy and blocks overlapping reservations. A denial keeps the reservation. Contact operations for disputed decisions or legacy assignments with an unknown handoff state.

**Upcoming capacity** divides reserved places by capacity for future open and filled requests across the workspace, independent of pagination. Empty schedules have no percentage. **Earnings** sums each provider field separately and preserves decimal strings. Missing fields stay missing. A reported zero contributes one observation. Latest update is the most recent reconciliation in the currency group. Posted prices, projections and estimates never increase the total. No currency conversion takes place.

### Time to fill a gig

In **Manage gigs and assignments**, choose **Gig outcomes**. The administrator response groups non-cancelled requests by one or multiple places. The window filters request creation timestamps, so each request has one vote regardless of capacity or application volume.

- **First acceptance** uses the earliest assignment creation, even if later cancelled. Requests without a booking stay visible in counts and have no duration.
- **Current roster** uses the latest non-cancelled assignment creation for requests whose retained assignment count equals capacity. This can include replacement workers. Earlier points at which a request was full cannot be reconstructed reliably from current rows.
- **Below capacity** includes every request with fewer retained bookings than places. It can include past or paused work. It is not a count of available shifts.

The two median samples can differ. For example, a two-place request first booked after 48 hours and completed by replacement at 120 hours, plus another partially booked after 24 hours, give a 36-hour median first booking and a 120-hour median current roster. Zero hours is valid. Missing observations have no median. A reservation mismatch or assignment outside the request-to-cutoff interval suppresses the fill report. The personal endpoint omits these aggregates.

### Shift completion and repeat workers

The same outcome response includes a second cohort based on scheduled end time. Compare `end_at` against the same inclusive window even if the application was submitted earlier. A future shift contributes nothing to this cohort. An empty application cohort can still have due shifts.

- **Completion** divides completed assignments by all assignments due. Completed, cancelled and still assigned or in progress at cutoff must sum to the total due. The last group is labelled overdue. It can include delayed provider updates.
- **Provider matches** count completed assignments with a completed external status and reconciliation timestamp between scheduled start and cutoff. The denominator is all completed assignments. A missing provider record alone cannot establish failed fulfilment.
- **Repeat workers** count distinct workers with two or more completed assignments divided by distinct workers with at least one. Only the workspace administrator response includes these counts. The period is based on scheduled end because the assignment table lacks a dedicated completion timestamp.

For example, three completions by two workers, one cancellation and two overdue shifts yield 50% completion and 50% repeat workers. One matching provider record gives 33.33% coverage. A zero denominator yields an unavailable rate. This example uses the SQL test fixture.

### Provider adapter contract

V029 supplies a transactional command queue and snapshot receiver. No external service is connected. After explicit provisioning approval, bind a dedicated provider login and code to each permitted tenant in `integration.gig_provider_binding`. Grant that login only schema usage and execution of the two integration functions below. Use the actual bound session login. Role switching cannot supply a different provider identity.

1. Call `integration.claim_gig_command(tenant)` in a short transaction. Commit the lease before contacting the provider. Send the stable command key as the provider's idempotency key. An unacknowledged command can be claimed again after five minutes. Cancellation delivery waits for the provider reference.
2. Authenticate the provider response outside PostgreSQL. Map its complete state to `integration.reconcile_gig_snapshot(tenant, assignment, event, reference, observed, status, currency, estimated, total, projected)`. Amounts are per assignment with up to two fractional digits. Use NULL for missing fields. Use a stable event ID unique across that provider and a timezone-aware observation time.
3. Handle applied, duplicate and stale outcomes separately. Quarantine NULL results or uniqueness conflicts for review. An accepted snapshot closes the matching delivery. Supported states are assigned, in_progress, completed, cancelled and cancellation_declined. An assigned refresh preserves a pending cancellation. A shift entering progress ends the pre-start cancellation window.
4. Before production, verify provider authentication, retry limits, outage alerts, reference recovery and provider-side deduplication against a sandbox. Reconcile legacy assignments before enabling cancellation for them.

## Private candidate phone

In the API-backed Candidate or Student workspace, choose **Private phone**. These routes use the authenticated person's profile without an employer ID. GET `/api/v1/candidates/me/phone` returns the active country choices and either a masked primary phone or null. A pre-V030 database reports `available=false`. POST to the same route with action `save`, `country` and `number`. For replacement also send the observed `contact_id` and `row_version`. For removal send just `action=remove` and that ID and version. The API never supplies a full stored number. Keep this POST body out of request logs and tracing.

Saving writes a private primary phone. The number begins with a plus sign followed by 8 to 15 digits. An Indian number must start with +91. This checks shape and prefix only. No SMS verification or ownership proof is implied. The country belongs to the number, independent of residence and login. A changed country or number clears verification. The API rejects extra fields and responds with 409 for a stale version, missing owner, or inactive country. Refresh before retrying. Older databases reject writes with 503.
