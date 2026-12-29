# Talentra delivery review · 28 December 2026

Gate 2 remains open. This review supersedes earlier milestone status estimates. Use the [acceptance matrix](acceptance_matrix.csv) for individual exceptions.

## Accessibility review

The offline release check runs [the Chrome accessibility test](../backend/tests/accessibility.cjs) on the local public build. It checks seven routes and all ten sample workspaces at 320, 390 and 1,280 CSS pixels. It requests reduced motion, uses keyboard input to select, enter and leave each role, and checks for page overflow and automated axe-core violations tagged WCAG 2.0–2.2 A or AA. The scan covers initial page states. It does not certify conformance or verify private records.

The [private browser journey](../backend/tests/hiring.cjs) runs the [same scanner](../backend/tests/scan-page.cjs) at 17 checkpoints with intercepted identity and API traffic. These include the team directory, screening authoring and application errors, contact details, campus consent, employer and recruiter reports, gig applications, sourcing, billing and platform warnings. It checks Sources at 320 CSS pixels and the other checkpoints at 390. The candidate must be able to correct a missing selection without retyping the earlier answers.

Before closing NFR-007, record the reviewer, browser, assistive technology and build. Use Tab and Shift+Tab without a mouse through role selection, the monthly chart, a queue decision and an export. Check that every focused month is visible, that a screen reader announces the date, unit and value, and that a denied refresh removes stale results. Repeat with 200% and 400% browser zoom. Check the private build with an approved account and document failures by route and role.

## Offline release check

From a checkout with Python 3.11 or later, Node.js, npm and Chrome, activate a project virtual environment and install the dependencies once.

```powershell
python -m pip install "./backend[dev]"
npm.cmd ci --prefix backend
npm.cmd ci --prefix frontend
```

Run the release check from the project root.

```powershell
python scripts/verify_release.py
```

The runner exercises the repository, backend and frontend tests. It checks the reviewed aggregate file, builds the public and authenticated sites in separate temporary directories, verifies the exact API rewrite list, opens the public routes and runs all ten role views at mobile size. The public checks include in-memory placement, shift and hiring walkthroughs and a separate password-protected run with a temporary random value. The temporary Next servers use loopback and stop after each check. The runner leaves the developer's active build and local benchmark captures alone.

Authentication tests verify signed tokens against a temporary local public-key endpoint. They simulate database results. Browser tests simulate the identity provider and application API. The live database readiness test is deliberately skipped in this command. Use the separate QA checks below and a staging login for integration evidence.

The [GitHub workflow](../.github/workflows/release-checks.yml) runs the same command for pushes and pull requests targeting `main`. Use the manual trigger to rerun a release candidate. It has read-only repository access and no deployment or PostgreSQL credentials. Check its run result for the exact commit before presenting that commit.

## Browser to PostgreSQL

Use the [browser runner](../scripts/verify_browser_qa.py) only with explicit approval for the isolated V031 demo on `127.0.0.1` port `55439`, database `talentra_restore_qa`. It temporarily writes identity mappings using `postgres`. The actual web server logs in separately as `talentra_app`. No migrations or role grants run here. Ordinary offline CI never starts this test.

1. Prepare a fresh V031 demo with standard application grants, the eight unlinked demo accounts, two demo tenants and one application. Keep other writers off this target. The application login must have its own temporary credential. Both connections verify the PostgreSQL certificate against the supplied trusted root. The server certificate must cover the loopback address.
2. Install Chrome, both sets of Node dependencies and the Python environment from the offline check above. Add the optional Python browser dependency with `python -m pip install "./backend[browser]"`.
3. Set the following PowerShell variable to the path of the trusted public certificate and run the test from the repository root. Supply the two passwords only at the hidden prompts.

```powershell
$QaRootCert = Read-Host "QA root certificate path"
python scripts/verify_browser_qa.py --root-cert "$QaRootCert"
```

4. The runner checks the server and fixture before linking the accounts. A temporary Next build routes to a loopback FastAPI process. Chrome handles the real website and redirects. The test identity service provides discovery, the authorization code and signed tokens. The code exchange checks the PKCE challenge and return address. FastAPI verifies the signature, audience and issuer, resolves each subject and sets transaction-local identity. PostgreSQL serves the reports under row security. One pooled database connection is reused across roles.
5. Require ten permitted views, three specific denials, sign-out and identity cleanup. A failed run must never be counted as passing from a previous report. On interruption, inspect the fixture for leftover mappings and remove only confirmed test bindings through the approved setup process before reuse. Retire the temporary application credential after the exercise. The runner leaves operator-managed credentials unchanged.
6. A successful run writes `benchmark-results/local-browser-qa.json` after cleanup. Inspect the timestamp, expected role labels, entry methods and outcomes. Only after review, copy that single file to `frontend/app/evidence/browser-qa.json`, run `python scripts/scorecard.py` and repeat the offline suite. The scorecard generator rejects extra fields and missing or unexpected scenarios. Never publish the full local results directory.

See [the dated run and remaining gaps](qa_v031.md#browser-to-postgresql). A separate staging sign-in still needs an actual identity provider, dedicated business accounts and a representative workspace.

## Quick role verification

For the signed-in workflows alone, run this from PowerShell on the machine with an approved V026, V027, V028, V029, V030 or V031 demo database and backend dependencies. V028 adds a four-question publication and a restricted review with negative checks for mismatched jobs, blocked access, placement visibility and revoked assignments.

```powershell
python D:/Downloads/Talentra/benchmarks/field_report.py --workflows-only
```

Enter the password at the hidden prompt. This mode uses only `talentra_restore_qa` on loopback port 5432. It verifies the migration list, switches to the restricted role inside the transaction, exercises hiring, sourcing, gig scheduling and billing, then rolls back and checks runtime controls and fixture removal. Sequence values may advance. It leaves the full report and benchmark untouched. A pass covers direct handler calls with demo actors. Verify the real identity provider separately.

## Run the rollback suite without benchmark data

For an approved disposable demo database with the matching role grants, use the following PowerShell command. It prompts once for the password, checks the exact migration sequence, then runs the role workflow, SQL fixtures and two-session tests for the installed version. It stops at the first failure. It leaves the saved benchmark report untouched and never opens the benchmark database. It does not apply migrations. Use a fresh fixture while the seed shift is still in the future. Leave provider bindings and dispatchers off. Sequence values may advance.

```powershell
python D:/Downloads/Talentra/benchmarks/field_report.py --qa-only
```

The default port is 5432. For a separately approved isolated cluster on 55439, append `--qa-port 55439`. This option is accepted only with `--qa-only`.

## Local operator run

From Windows PowerShell on the original machine, with backend dependencies installed, run once and enter the PostgreSQL password at the hidden prompt.

```powershell
python D:/Downloads/Talentra/benchmarks/field_report.py
```

V029 adds [gig decisions](../tests/gig_decisions.sql) and two-session acceptance versus withdrawal to the full report. Use a fresh disposable demo fixture with a future seed shift and no provider binding or active dispatcher. The SQL fixture simulates a provider inside the rollback transaction. The quick role command covers only local cancellation, release and withdrawal for V029. It cannot certify provider delivery.

The script targets local port 5432 as postgres. It requires the existing synthetic talentra_bench and the disposable, already seeded talentra_restore_qa through V026, V027, V028, V029, V030 or V031 with restricted talentra_app grants. From V027 onward the full report adds placement revocation and two-session contention checks. It creates no database, applies no migration and never resumes the loader. The benchmark session is read-only. QA workflow fixtures run with rollback. As with other PostgreSQL rollback tests, sequence values may advance.

Open **PostgreSQL** in the local Next.js site and choose **Refresh report**. For later sessions, run the following from the frontend folder after installing dependencies and building. Keep this mode bound to loopback.

```powershell
$env:TALENTRA_LOCAL_EVIDENCE='1'
npm.cmd start -- -H 127.0.0.1 -p 3181
```

The site reads a local aggregate file on request. It never accepts the operator password. The Vercel route ignores the local flag. The saved release stays visible until a benchmark capture reconciles. The local run identifier is in UTC. The query list can take several minutes, particularly Q05. Each new run replaces the current report. Keep the prior report privately if you need to compare runs.

- Inspect `benchmark-results/field.json` for pass or failure, counts, sample times and trial indexes. A missing check means no result. Do not present a partial file as completion.
- Inspect `benchmark-results/<run>/Q01.json` through `Q12.json` privately for PostgreSQL plans and buffers. They may include constants. Neither raw plans nor local reports belong in Git.
- The API handler uses known QA principals inside transaction-local role context. Candidate analytics must be denied. This does not exercise browser authentication, OIDC token verification or a network connection as the runtime login.
- Inspect actual recruiter and placement revocation in [the rollback test](../tests/assignment_revocation.sql). The [module queries](../benchmarks/module_evidence.sql) report zeros for missing seed coverage. The reserved-word scan counts matches on tables and columns by column row. Review other physical identifiers separately.

## Reading the local verification results

The **Scale target and grants** check requires 1M profiles, 1M distinct applicants, 100k jobs, 5M applications, all 1,000 expected active placement grants and zero broken links, missing histories or unassigned jobs. A partial capture can reconcile and still fail this check. The command continues collecting plans and exits unsuccessfully when a check fails. The local report also records table and index bytes separately under `storage`.

On the disposable QA fixture, [two-session checks](../benchmarks/qa_contention.py) take the same wallet debit, gig application, overlapping licence period or device registration through two connections. The first must appear in the second session's PostgreSQL blocker list. The second must then succeed after the first rolls back. Both transactions roll back. This covers contention and recovery. Persisted winner and retry behavior after a commit still require a separately authorized fixture. [Licence boundaries](../tests/licence_boundaries.sql) also exercise adjacent periods, overlap rejection and a third device on a two-device licence. The mart check compares each application with its current job version, attribution, status and submission date and verifies the refresh watermark.

## Docket coverage

| Phase and backlog | Implementation | Evidence still needed |
| --- | --- | --- |
| 1 · B1–B23 | PostgreSQL, canonical candidate, jobs and applications in V001–V003. [Architecture](architecture.md), [dictionary](data_dictionary.md) and [decisions](decision_log.md) | Team review of entity coverage, identifiers, nullability and PII. Compare the generated diagram and dictionary to the approved database catalog. |
| 2 · B24–B35 | Tenant and organisation membership, assignment policy, gig exclusions and acceptance workflows. [Overlap test](../tests/gig_overlap_test.sql) | Independent simultaneous capacity and conflict attempts. Review revocation evidence. |
| 3 · B36–B47 | Sourcing V003, licensing and billing V005, subsequent security and workflow fixes. [Integrity checks](../tests/concurrency_and_integrity.sql) | Concurrent seat, device, wallet and period tests. Consultant denial and consent evidence. |
| 4 · B48–B59 | V006 notifications, V025 identity, V026 private application mart with observed job versions. [Analytics walkthrough](analytics_showcase.md) | Confirm omitted Section 8 list. Verify live event facts and scheduled refresh, document omissions and obtain Gate 1 review. |
| 5 · B60–B64 | Separate demo and scale seeds, [resumable handoff](team_runbook.md) | Last release has 3.1M of 5M applications. Verify prefix and capacity before authorized resumption. Verify final visibility grants and fill empty module fixtures. |
| B65–B70 | 12 read-only plans and distributions, module counts, audit and role checks | Collect new full-load results, OS, CPU model, RAM and storage details. Review plans with zero result rows. |
| B71–B73 | [11 module trials](../benchmarks/index_trials.py) compare planner paths under one snapshot per case | Verify chosen index and representative data. Repeat on approved representative fixtures before claiming any index benefit. |
| B74–B79 | Scaling and privacy notes below, [security design](security_model.md), per-actor checks | Verify threat controls including actual user sessions and audit completeness. |
| B80–B82 | [Backup and restore runbook](database_handoff.md) | Owner-approved fresh restore target, timed restore, count checks, RTO comparison, security review and team sign-off. |

## Recruiter job counts

For a focused Q05 comparison, run this from PowerShell on the machine with the local synthetic benchmark. The command prompts for the local operator password without echoing it. Keep the password out of shell history and chat.

```powershell
python D:/Downloads/Talentra/benchmarks/field_report.py --recruiter-only
```

The command opens only `talentra_bench` on loopback port 5432 as postgres. It verifies a repeatable-read, read-only transaction. It does not connect to QA or Neon, change the data, resume ingestion or replace the full report. It can consume substantial CPU and temporary disk. Run it once with ingestion idle and avoid running the full report at the same time. Each statement has a five-minute timeout.

1. **Reconcile.** Compare both full result sets, including duplicate multiplicity, job IDs, titles and application counts, with `EXCEPT ALL` in both directions. Remove the top 50 limit for this check because ties can move between pages. Require at least one assigned job and one application. Empty individual jobs still count.
2. **Measure.** Warm each limited query once, then collect five pairs in alternating order in the same snapshot. This reduces order bias. It cannot eliminate caching, laptop load or the extra first position for the original in the odd-numbered sample. Record execution milliseconds and the top node's inclusive block counts. A shared read may come from the OS cache.
3. **Review.** Open **PostgreSQL → Recruiter job counts** in the local evidence mode described above. Refresh the report. Compare p50, p95, p99, median shared hits and reads, and temporary blocks. The standalone trial has its own UTC cutoff and workload totals. It can differ from the market capture. The saved baseline remains labelled separately when a matched result is unavailable.
4. **Decide.** If counts disagree, investigate scope, duplicate memberships and empty jobs first. If both forms reconcile, inspect plans and repeat on representative sparse and dense assignments. Preserve the original until runtime access checks, stable latency gains and acceptable spill costs are established. An owner run cannot prove application-role latency or access.

Both the focused command and full report write the latest local trial to `benchmark-results/recruiter.json`. Individual EXPLAIN files stay in their run directory. The website uses only validated counts, latency percentiles and buffer medians. Never upload these operator files. The public build uses the reviewed release baseline. No paired improvement has been measured for this release.

## Interpreting the plans

B70 uses one warm-up plan per query and five measured server execution times, with linear interpolation for p50, p95 and p99. Query snapshots are independent. Keep ingestion idle when comparing. The owner run measures physical cost only. In the QA trials, scan mode discourages index, index-only and bitmap scans transaction-locally. Normal mode enables them. No index is dropped. Ordering and cache effects remain. A result with no rows, no index use or only a subplan index is inconclusive. This comparison cannot establish the isolated benefit of a specific DDL change.

Look for key order supporting equality then recency in audit, wallet and application history. Compare partial indexes for open gig windows, unreleased seats, queued deliveries and current job versions. Check lookup selectivity for skills, geography, tenant organisations and sourcing jobs. Compare heap reads and write overhead before retaining a new index.

## Scale and recovery

At 10M profiles and 100M applications the profile count grows 10× and application rows about 32.26× versus the saved partial capture. Average applications per profile grow from 3.1 to 10. The 3.78 GB mixed database size includes fixed, profile and history costs. Multiplying the whole footprint by either factor would misstate capacity. Measure table, TOAST and index bytes separately and add WAL, temporary spill, backups and working space before provisioning.

Q05 is the first investigation. Its prior p95 was 73.05 seconds. A high-fanout recruiter can require counting millions of application rows before ranking 50 jobs. The runner compares all rows with [per-job preaggregation](../benchmarks/recruiter_counts.sql) using EXCEPT ALL in both directions before timing the alternative in the same snapshot. Inspect recruiter_trial and Q05-candidate.json locally. Keep the original for sparse assignments until tested. The active membership unique index prevents duplicate counts and a left join retains empty jobs. Never expose owner counts to runtime roles. A linear work estimate for scanning 100M rows is 32.26 times the earlier row visits, not a latency forecast.

Keep applications unpartitioned until plans show time pruning would help. Existing application identities and cross-table references must survive partitioning. Consider monthly partitions first for historical notification deliveries when retention and date scans justify them. Keep pending-queue polling indexed across retention boundaries. Benchmark late deliveries, retry deduplication and partition maintenance before migration.

## Sensitive data and sign-off

| Scope | Required handling before release |
| --- | --- |
| Profile, organisation, gigs, administration | Restrict identity/contact reads by purpose and block rules. Mask support displays. Encrypt sensitive identifiers with managed keys and retain provider tokens where possible. Keep gig fulfilment references separate. |
| Sourcing, licences, payments | Limit exports to consented fields. Store provider references only, redact receipts, revoke sessions on entitlement changes and keep operator credentials out of clients. Verify callback authenticity before ledger credit. |
| Notifications, community and analytics | Restrict delivery addresses, redact errors and moderate public fields. Exclude raw recipients and message bodies from reporting. Review small groups for reidentification risk. |

These are release requirements. Validate encryption and key custody, provider controls, MFA, retention and the audit trail independently. A successful demo is insufficient for production sign-off.

## Workspace directory rollout

[28 December QA results](qa_v031.md) cover the isolated V031 fixture, including the application login with locally signed identities. External provider checks and representative workload comparisons remain open.

V031 modifies two authorization helpers and adds one narrowly scoped directory function. Table, column and FK inventories match V030. A structural match alone cannot verify these functions.

1. On an approved disposable target, confirm the migration owner has access to the protected tables used by the existing security helpers. Review accounts, memberships and roles with future dates or invalid lifecycle states before applying V031 through the migration runner. Previously accepted assignments may now be rejected.
2. With the standard runtime grants, run the [QA procedure](#quick-role-verification) on the approved seeded target. The [directory test](../tests/workspace_directory.sql) checks restricted reads, another person, a tenant-scoped request, revocation, ended membership and tenant deletion. Changes roll back. V030 still receives structural checks without V031-only tests.
3. With the actual API login and a verified identity, check one matching workspace, two matching workspaces with identical names, an empty result and an invitation to a different workspace. Revoke access in another session and refresh. Both the report and stale option must disappear. Repeat with an unrelated personal account. Verify no directory calls on candidate, student, worker or platform views.
4. Compare the same tenant and role query plans before and after the helper changes. Record query timings, role, revision, row counts and reviewer. Stop release on a visibility difference outside the intended exclusions.
5. Roll back the browser and API deployment together if navigation fails. Preserve the stricter authorization rules. Database corrections require a reviewed forward migration. Never edit an applied version.

## Private phone rollout

On an approved disposable target through V029, review `psql -X -v ON_ERROR_STOP=1 -f benchmarks/phone_preflight.sql` under the migration owner with the target selected securely. The read-only query refuses partial RLS visibility. All three counts must be zero before applying V030. Resolve legacy exceptions with the owner. Never export numbers or infer countries to force a migration through.

Use the team's migration runner for the approved version. Recheck role grants with the approved setup process. Run `python benchmarks/field_report.py --qa-only` on the matching seeded local QA target. V030 includes [rollback checks](../tests/private_phone.sql), candidate API operations and two competing attempts to create a primary number. A successful run requires the second session to block and recover after the first transaction rolls back. Verify the actual mobile and desktop session separately, including a stale edit from two tabs.
