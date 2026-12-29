# Talentra analytics walkthrough

Open **Analytics** at `/insights`. The 50 IDs follow the [presentation register](presentation/kpi_register.csv). The supplied 12-page docket references a Section 8 list that is absent from that copy. Confirm the final KPI list with the organizers before claiming complete coverage.

## Investigate hiring delays in the signed-in workspace

1. Select **Progression** and choose 90 days. Read the submission count, date boundaries and unknown history count before interpreting speed.
2. Compare **Median to first change** with **Still waiting**. If the median drops but the over-seven-day queue grows, review the oldest assigned submissions. A withdrawal can shorten the median without any recruiter reaching out.
3. Compare **Applications per posting** with the count of postings receiving no submissions. A few busy listings can conceal many empty ones. Exclude drafts and compare similar publication ages before changing sourcing spend.
4. Choose **Offered**. Compare current offers with applications that ever reached an offer, then inspect the offer-to-join denominator and unmatched joins. Switch to ten days to see how much follow-up recent submissions have had.

## Show a decision in the public simulation

1. Open Offer-to-join rate. Inspect one weekly point against the prior window. A missing point means there were no eligible observations. A zero means there were observations and no successes.
2. Compare the five source bars and the denominators beside them. Recent submission cohorts have had less time to join. Check start dates before interpreting a decline as a sourcing problem.
3. Search for retention and switch between 30 and 90 days. Day 30 requires 30 elapsed days. Only mature registrations contribute.
4. Choose Financial, then Net collections. Reconcile gross payments less refunds and export the filtered CSV. The amount measures cash flow. Revenue recognition needs separate accounting rules.
5. Open calculation notes to review the proposed source and outstanding evidence for any KPI. Use the benchmark link for the separate measured synthetic database capture.

## Follow a hiring decision across two public samples

Open **Recruiter** at `/login` on the public build. The two synthetic jobs have 128 and 86 applications. These records live only in the tab.

1. Choose **Frontend engineer** and filter to **Interview**. Move application FE-001 to Offered. Interview drops from nine to eight. Offered rises from five to six. The total stays at 128.
2. Switch to **Candidate** and open the sample. FE-001 now shows Offered. Withdraw the application.
3. Switch back to **Recruiter**. Choose Withdrawn and find FE-001. There is no further stage action. Sign out to reset the sample.
4. In a fresh sample, choose Offered and move one record to Joined. The last open position fills and Joined becomes unavailable on the remaining offers.

## Review a recruiter's live queue

In the API-backed site, open **Recruiter**, load an authorized workspace and choose **Review applications** on an assigned job. Select a stage bar to see its applications. **Applied 7+ days ago** focuses on records still in Applied at least 168 hours after submission. A record that moves into Screening leaves that group. **All stages** restores the full visible job queue. Refresh checks access again.

These bars count current applications across all pages. A person who has joined contributes to Joined alone. The separate progression view answers how many applications reached a stage over time. The queue omits records the recruiter cannot see and may differ from the employer's report. An empty queue cannot establish that nobody applied.

After a successful stage update, keep the queue open and check **Overview**. The old charts and timestamp disappear until the API returns a verified snapshot. If the same jobs remain visible and no other activity occurs, moving one application from Applied to Screening decreases Applied by one, increases Screening by one and leaves the total unchanged. A rejected edit makes no such change.

The employer's **Publish and assign** action also refreshes the report after confirmation. A new published job with no submissions increases the published count without increasing applications. If either refresh fails, check access and reload the workspace before attempting another write. A failed read does not undo a saved change.

## Follow a teammate's changes

1. Open **Overview** as a recruiter, employer admin or workspace admin. **Report refresh** starts on **Manual**. Choose **Every minute** or **Every 5 minutes**. The setting applies to this open workspace. The public simulation never polls a private API.
2. Select Screening. Have another authorized reviewer move a visible application into Screening. The next successful read updates the count and timestamp. If the statuses change order, the selection follows Screening. Compare only applications visible to both reviewers.
3. Recruiters also get a fresh read of the current assigned jobs or queue page. Unchanged applications retain their draft stage selection. If the application version changes, the old selection and open answers are discarded. Review the updated application before making another decision.
4. Hidden tabs skip scheduled reads. Returning after the interval triggers one catch-up read. **Demand** and **Progression** pause scheduling because they verify exports separately. Returning to Overview, Activity, Sources or Top jobs starts a new interval. Use **Refresh data** to reload immediately.

The interval starts after each successful report read. Network time adds to it. The report and recruiter queue use separate requests, so simultaneous changes can produce different cutoffs. A denied report clears the workspace view. A missing assignment clears the report when the selected job's pipeline is rechecked.

## Demonstrate a gig cancellation

Open **Gig worker** at `/login` on the public build. This sample runs entirely in the current tab. The private workspace uses authenticated API calls and keeps provider actions outside the browser.

1. Compare the reserved 09:00–13:00 shift with the orange overlap at noon. A 13:00 start is allowed.
2. Request cancellation. Inventory check stays blocked until you simulate confirmation. A decline keeps the booking. Reset shifts to try the other outcome.
3. After confirmation, apply for both remaining shifts. Switch to the **Employer admin** sample and open it. One of four places is already held by another worker. Assign Inventory check. Two places are now held. Closing crew overlaps and cannot be assigned to this worker.
4. Return to **Gig worker**. Compare the earlier earnings in INR and USD. A zero has a reporting record. A dash means no reported amount. The new booking contributes no earnings. Signing out resets the schedule.

## Evidence and delivery

The demonstration uses 365 deterministic UTC days anchored to the release date. Hiring stages and channel counts come from the overview scenario. Other inputs, including operational snapshots, monetary values and duration histograms, are illustrative. They do not model a reconciled transaction ledger. Role selection narrows the catalog only. This public route never reads private workspace records.

| Docket item | What the demonstration shows | Required for live reporting |
| --- | --- | --- |
| B49 | Metric inputs, measures and aggregation rules | Validate fact grain and event uniqueness against each source |
| B52 | Dates, acquisition source and impact groups | Resolve historical dimension keys and ownership |
| B55 | Channel totals reconcile to cohort totals | Validate joins and visibility grants without multiplying applications |
| B58 | Report cutoff and comparison windows | Implement refresh watermarks, replay, late corrections and reconciliation |

A live implementation needs authenticated, tenant-scoped aggregates. Confirm permissions separately for each actor. Suppress unavailable measures until validated. Keep the simulation and database capture separate. No warehouse migration or scheduled refresh is included.

## Checks

From the repository root run `node --test frontend/insights.test.mjs frontend/release.test.mjs` and `node frontend/analytics-check.mjs`. Build and start the Next.js app, set `TEST_ORIGIN` to its local origin, then run `node backend/tests/insights.cjs`, `node backend/tests/studio.cjs` and `node backend/tests/next-dashboard.cjs`.
