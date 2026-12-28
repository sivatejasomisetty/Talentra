# Team access and benchmark handoff

For a complete copy on a teammate's machine, follow the [database transfer and restore guide](database_handoff.md).

## Keep the large load local

The docket calls for a laptop run with 1 million profiles, 100,000 jobs and 5 million applications. Keep the existing talentra_bench loader running alone. The larger 10 million profile and 100 million application case needs extrapolation. Share aggregate evidence with the team. Keep PostgreSQL on the private host.

## Follow the running Windows loader

In the repository root, PowerShell can run `./scripts/watch_local_loader.ps1` in a dedicated terminal. Use `-Once` for a single sample. Run one watcher at a time. It observes local psql batch arguments every 15 seconds for the specific loopback benchmark, 50,000-row batches and 5M target. It writes only times, numeric bounds and matching process count to the ignored benchmarks/local-runner.json. A command sample cannot establish success. The last batch can disappear before the visibility grants and ANALYZE finish.

Open the dashboard locally in Chrome or Edge. Under Import monitor choose **Follow local file** and pick local-runner.json. A browser without the picker can use **Choose a capture** for a one-time read. A runner sample older than 45 seconds is stale. Browser polling stops when you close the page. The Windows watcher exits after three absent samples or 24 hours. To request an earlier stop, create an empty file named benchmarks/stop-runner-watch. Remove that marker before restarting the watcher.

For database visibility use a separate idle local psql session with no open transaction. Run `\i D:/Downloads/Talentra/benchmarks/watch_load.sql` and follow local-load.json. This takes eleven samples one minute apart, plus query time. It includes lock blocking, wait category and the oldest observed application insert duration. If interrupted, close that dedicated session. A long elapsed time alone does not identify a lock. Do not start another seed or terminate a writer based on an elapsed timer.

## Show the import during the demo

Open benchmarks/analytics_dashboard.html and choose **Import monitor**. In a separate idle psql session with no open transaction, connected to local talentra_bench on port 5432 with visibility of the scale rows, run the following.

```sql
SELECT current_database(), current_user;
\i D:/Downloads/Talentra/benchmarks/capture_load.sql
```

Choose benchmarks/local-load.json in the monitor. Click any square for its application ID range. This local file stays in the browser. Run the capture again and reopen it for a fresh observation. Both capture scripts assume this checkout is at D:/Downloads/Talentra. Adjust the output paths in a different checkout. Confirm the capture timestamp before presenting. An error can leave an older file on disk.

Check the connection locally and omit connection details from evidence. The query probes one deterministic application ID per 50,000-row batch. Missing markers can reflect RLS. Old markers can reflect previous attempts. Even 100 visible markers cannot prove completeness. After the last insert, allow the loader to finish its visibility grants and both ANALYZE statements. Save the exit status.

After completion and with sufficient space for PostgreSQL temporary files, generate the seven-check report. This runs a full read-only scan with a 15-minute timeout. It can be expensive and should run separately from timed benchmarks.

~~~sql
\i D:/Downloads/Talentra/benchmarks/capture_audit.sql
~~~

Open benchmarks/local-audit.json in the same monitor. It compares exact synthetic profile, job, application and distinct applicant counts with the laptop targets. It also counts invalid scale candidate or tenant links, missing status histories and jobs without active assignments. The application cohort is defined by matching scale job IDs. A local JSON file is a presentation aid and can be edited. Keep the original test output for independent verification.

After completion, use the same authorized local session to run the read-only counts and record the scale-prefixed totals separately from the demo totals.

```sql
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
\i benchmarks/row_counts.sql
SELECT pg_database_size(current_database()) AS database_bytes;
COMMIT;
```

For full integrity checks use the README benchmark validation workflow on a confirmed disposable test target with the demo prerequisites. It includes business tests that perform writes. Record the commit, counts, history coverage, failing checks and machine specifications. Collect top-ten query plans and p50/p95/p99, index comparisons, access and audit results, and a timed restore into a separate empty target before Gate 2 sign-off.

## Give each teammate an account

1. Use a small approved integration database for the team demo. Host FastAPI with private network access to PostgreSQL and an HTTPS address reachable by teammates. Keep the database URL in the API secret store. Use the restricted talentra_app role over TLS. Give maintainers individual infrastructure invitations through the owner. Use disposable branches for migration work.
2. Verify V025 and the app grants including security.resolve_external_identity on the chosen target. The owner must confirm the project, branch, database and role before any provisioning. The current code performs no account creation on login.
3. Register a public browser client in the team's identity provider. Enable authorization code with PKCE, fragment response mode, discovery and token endpoint CORS for the exact UI origin. Register the exact HTTPS origin plus /analytics as redirect URI. For local testing use http://127.0.0.1:8000/analytics if supported. Issue signed JWT access tokens for the configured API audience. The client sends the audience parameter and requests openid. Use a distinct browser client ID and API audience.
4. Configure OIDC_BROWSER_CLIENT_ID, OIDC_ISSUER, OIDC_AUDIENCE, OIDC_JWKS_URL and DATABASE_URL in the backend environment. From backend, install the Python dependencies per its README, run npm ci and start python -m uvicorn app.main:app --host 127.0.0.1 --port 8000 for local use. Keep node_modules/oidc-client-ts available at runtime. Disable logging of authorization headers, callback parameters and request bodies.
5. Invite individuals through the provider. Through the approved provisioning workflow link each verified issuer and subject to one active identity.user_account. Never match accounts by display name or grant a role from a browser selection. Give workspace members their workspace UUID separately. The API verifies membership and permission on each request.
6. Open /analytics and sign in. Without browser configuration the page provides synthetic preview only. The browser keeps the access token in memory. Refreshing the page or ending the local session clears local access. Sign out of the provider separately on shared machines.

| Person | Link or assignment | Acceptance check |
|---|---|---|
| Student or candidate | Own candidate profile, campus affiliation where appropriate | Personal application count, no hiring access based on student status |
| Gig worker | Own gig worker profile | Personal assignment count, no hiring access based on worker status |
| Recruiter | Active membership, recruiter grant, active job team assignments | Assigned jobs only, including when also a candidate or administrator. Verify that affiliation counts are absent. |
| Hiring administrator | Active membership and employer_admin or tenant_admin | Authorized workspace aggregates only |
| Placement officer | Active membership and placement_officer grant | Verify visibility with granted and ungranted records under RLS |

Test a revoked member, an unlinked identity and a second tenant. Verify denied refresh clears old data. Revoke memberships, job assignments and provider access during offboarding. Personal counts reflect visible rows. Workspace registrations count active affiliations. The dashboard does not report global benchmark progress.

### Check a shared hiring report

1. On the connected site, use an approved test identity with an active recruiter grant, a separate administrator grant and one assigned job among several. Sign in as Recruiter. Verify the job count against the assignment list.
2. Copy the Activity report link. Open it in another browser profile. The role and tab should be preselected. A recipient with only an administrator grant must be denied when requesting the recruiter view. They can explicitly choose their own authorised role.
3. Revoke the test recruiter's grant while retaining the administrator grant. Refresh the report and attempt a progression export in another open session. Verify the recruiter requests return 403, no file downloads and previous analytics disappear. Record the time of each request. An already displayed snapshot may remain until the next check.
4. Sign in explicitly as an administrator. Verify workspace-wide totals and active affiliations. Use the [role contract](backend_integration.md#hiring-report-access) to investigate discrepancies.

## Checks without a database

From backend run python -m pytest tests/unit -q and node tests/dashboard.cjs after npm ci with Chrome installed. The browser test uses a simulated API. Test the real provider callback, personal visibility, role matrix and simultaneous sessions on an approved disposable database before deployment.
