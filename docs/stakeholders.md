# Who decides what in Talentra

Start with the person affected by a decision. A dashboard audience is never an access grant. These are proposed responsibilities for team review.

## Identify stakeholders in five steps

Use the [DDD stakeholder register](ddd/stakeholder_register.csv) to record a stable
stakeholder ID, decision, minimum data, success measure, denied case, and approval
state for each role.

1. **Trace one record.** Start with the person who creates it, the person it describes and the workspace accountable for it. A candidate owns a profile. An employer owns the application to its job. A university receives revocable visibility.
2. **Identify the decision.** Ask who can act, who could be harmed, who supplies evidence and who can veto release. A provider owns fulfilment outcomes. A gig requester chooses the worker. Finance reconciles settled value.
3. **Specify the least information needed.** Record the actor, workspace, purpose, time window, permitted fields, expiry and revocation conditions. Deny unknown identities and unassigned jobs. Record the negative case before coding.
4. **Choose a measure and countermeasure.** Fix the counting unit, cohort, cutoff, time zone and exclusions. Pair faster hiring with block and revocation checks. Pair gig acceptance with cancellations and overlap failures. Pair recharge value with reversals.
5. **Confirm and revisit.** Have the business owner review one allowed case and one denied case. Engineering links the test and release revision. Operations records the outcome and review date. Reopen the decision if permissions, definitions or the source change.

## Decision owners

Metric numbers refer to the [planning register](presentation/kpi_register.csv). A referenced script is a review starting point. A reviewer still needs dated results for the scenario.

| Stakeholder | Decision and measure | Minimum access | Case to verify | Evidence |
| --- | --- | --- | --- | --- |
| Candidate | Choose which missing profile detail to complete. #15 Profile completion | Own active profile and score version only. | Reject a stale phone edit. A recruiter must never see a private number. | [Review](../tests/private_phone.sql) |
| Student | Review personal readiness before sharing a campus application. #15 Profile completion | Own profile and chosen application. A score never grants consent. | Revoke placement sharing. The employer retains one application and the student retains access. | [Review](../tests/campus_sharing.sql) |
| Recruiter | Decide which stage needs follow-up on an assigned job. #1 Stage conversion | Assigned jobs and visible applications in the chosen submission cohort. | Count repeat events once. After team removal, the same job must disappear. | [Review](../tests/assignment_revocation.sql) |
| Employer admin | Investigate offers that have not turned into joins. #4 Offer-to-join rate | Visible jobs in the job-owning workspace. Exclude unrelated tenants. | A join before an offer cannot count. An outstanding offer stays in the denominator. | [Review](../backend/app/api/v1/analytics.py) |
| Placement officer | Prioritise students with an outstanding offer. #4 Offer-to-join rate | Only active, explicitly shared university applications. Never expose the whole employer pipeline. | Expired or blocked access removes the contribution even when the grant row remains. | [Review](../tests/campus_sharing.sql) |
| Consultant | Review sourcing requests before assigning effort. #28 Consultant acceptance rate | Own engagements. Access to a profile additionally requires acceptance, permission and no block. | Exclude pending invitations. An accepted engagement alone must never release a blocked profile. | [Review](../tests/business_workflow_smoke.sql) |
| Gig worker | Review accepted applications and protect the next shift. #30 Gig acceptance rate | Own applications and assignments. Keep estimates separate from provider settlements. | Race two overlapping acceptances. Count an accepted then cancelled assignment only once. | [Review](../tests/gig_decisions.sql) |
| Workspace admin | Reassign unused seats or request capacity. #45 Licence seat usage | Active licences and live allocations for this workspace at the same cutoff. | At capacity a second simultaneous allocation must fail. Zero capacity has no utilisation rate. | [Review](../tests/licence_boundaries.sql) |
| Billing admin | Reconcile confirmed recharges before balancing the ledger. #39 Wallet recharge value | Authorised wallet, currency and settlement period. No cross-currency sum. | Replay a payment reference and its reversal. The retry cannot add value. | [Review](../tests/concurrency_and_integrity.sql) |
| Platform admin | Decide whether authentication failures warrant investigation. #47 Failed login rate | Restricted provider aggregates with independent attempt IDs. No passwords or raw tokens. | Successful sessions alone cannot reveal failed attempts. Withhold this rate until outcomes exist. | [Review](../docs/security_model.md) |

## Stakeholders beyond the ten sign-in views

| Stakeholder | Responsibility | When to involve them |
| --- | --- | --- |
| Guest or prospective customer | Explore only public synthetic reports | Verify a public build cannot retrieve private API data before each demo |
| Gig requester and external fulfilment provider | Requester approves capacity. Provider supplies authoritative outcomes and earnings | Reconcile dispatch, cancellation pending, replay and delayed outcomes before settlement |
| Identity and payment providers | Supply independent login outcomes and final payment references | Review missing outcomes, duplicates and reversals before using rates |
| Product and hiring leads | Approve event definitions, maturity windows and reapplication policy | Before each metric or eligibility rule becomes a decision criterion |
| Privacy and security reviewer | Review consent, PII, denial cases, access duration and audit completeness | May stop release on any unauthorised access |
| Database operator and independent teammate | Approve the target, run tests, restore into a clean destination and verify roles | Before migrations, handoff and recovery sign-off |
| Organisers and jury | Confirm missing KPI, performance and recovery criteria and inspect evidence | Confirm target definitions before judging compliance |

## Handoff example

A placement officer reports fewer applications after a grant expires. The student confirms revocation. The officer checks only the permitted aggregate. An assigned employer recruiter verifies that one canonical application remains. The privacy reviewer checks denial and audit evidence. The database operator investigates only if ownership changed or access persisted. Do not copy contact details into the issue.

Review the [release scorecard](scorecard.md) before assigning the next change.
