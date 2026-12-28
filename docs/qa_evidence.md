# What the twelve recorded QA steps establish

The local `benchmarks/local-qa.json` inspected on 28 December 2026 reports twelve entries marked `executed` and 26 migration versions for `talentra_restore_qa`. The artifact has no run timestamp, source revision, query output or identity proof. The following is a review of the current [runner](../benchmarks/qa_local.py) and scripts. The commands use PostgreSQL's local operator account. Only explicit role switches exercise the application role. Do not report twelve permission tests passed.

| Recorded step | Kind and execution context | Coverage in current source | Evidence still needed |
| --- | --- | --- | --- |
| create | Setup · operator | Create a new local database | Independent restore and timings |
| migrations | Setup · operator | [Migration runner](../scripts/apply_migrations.sh) through V026 | Version checksums, catalog parity and newer migrations |
| demo | Setup · operator | [Fixture](../seed/demo_seed.sql) completes | Replay equivalence and skew |
| functional | Observation · operator | [Counts](../tests/functional_smoke.sql) list relationships and capacity errors | Output was discarded. Nonzero defects would not fail this script. |
| local_grants | Setup · operator | [Database grants](../scripts/create_app_role.sql) excerpt, conditional on a non-superuser without RLS bypass | Actual ownership, inherited privileges and direct application login |
| application_mart | Assertions · operator | [Fact reconciliation](../tests/application_mart.sql), tenant scope, watermark, duplicate refresh and runtime privileges | Scheduled refresh, live freshness and retry recovery |
| business_workflow_smoke | Assertions · operator | [Connected records](../tests/business_workflow_smoke.sql) for profile, recruiter, placement, sourcing, gig, ledger and funnel | Runtime authorisation, particularly consultant consent and blocks |
| rls_isolation | Observation · application role | [Counts](../tests/rls_isolation.sql) in candidate, recruiter and placement contexts | No expected values asserted. Verify specific allowed and denied records. |
| concurrency_and_integrity | Assertions · operator | [Wallet, version and append-only checks](../tests/concurrency_and_integrity.sql) in one session | Concurrent interleavings require two independent sessions |
| gig_overlap_test | Assertions · operator | [Conflicting assignment, release and rating rules](../tests/gig_overlap_test.sql) | Simultaneous final-slot attempts and worker cancellation conflicts |
| campus_integrity_smoke | Assertions · mixed | [Eligibility rules](../tests/campus_integrity_smoke.sql) and restricted reads after revocation, block and workspace switch | Same record before and after actual session revocation |
| audit_event_isolation | Assertions · mixed | [Audit isolation](../tests/audit_event_isolation.sql), forged actor, restricted logs, emergency access and absent context | Direct login and independent audit review |

**Reconciliation** — Four setup steps, two observations and six scripts with assertions. This does not prove that today's files match the scripts used for the original capture. A reviewer should record a dated rerun against an approved target, including the revision and which role actually made each request.

## Follow-up by stakeholder

1. The operator verifies the exact database, schema version and runtime role. Never reuse the benchmark or a shared production branch for rollback fixtures.
2. The hiring lead checks [revocation on one canonical application](../tests/assignment_revocation.sql). Test a positive assigned recruiter and university grant before either is revoked.
3. The privacy reviewer validates denial for unrelated candidates, unaccepted sourcing engagements, blocked viewers and unauthorized profile edits. Record allowed and denied outcomes separately.
4. Finance and gig reviewers check [independent sessions](../benchmarks/qa_contention.py) under the [operator procedure](gate_review.md). Single-session results do not establish contention safety.
5. The release reviewer attaches redacted results to the [scorecard](scorecard.md) with the UTC run time, target version and commit. Any unverified item stays open.
