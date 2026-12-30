# Deploy Talentra on Vercel

The public site opens with a role directory and a dated [market report](lifecycle_plan.md). The product tour groups sample analytics and engineering evidence separately. The laptop can be offline during the presentation. Use a separate Vercel project from the existing ChartDB deployment.

## 1. Publish the dashboard

1. Confirm the Git provider has your latest reviewed commit on main. Check that frontend/app/benchmark/results.json, frontend/prepare-report.mjs, frontend/package.json and frontend/package-lock.json are present in that remote commit.
2. Open [New Project](https://vercel.com/new) under the team that will maintain Talentra. Import the Talentra repository. If ChartDB already uses this repository, create another project for the dashboard.
3. Set the following values before selecting **Deploy**. See [Vercel's monorepo guide](https://vercel.com/docs/monorepos) for configuring the root directory.

| Setting | Dashboard value |
|---|---|
| Project name | talentra-analytics, or an available name |
| Root Directory | frontend |
| Framework Preset | Next.js |
| Production Branch | main |
| Install Command | npm ci |
| Build Command | npm run build |
| Output Directory | Leave the Next.js default |
| Environment Variables | Leave TALENTRA_API_ORIGIN unset for the benchmark |

4. Open the production URL shown by Vercel. Save the actual domain and deployed commit in the team handoff notes. The repository also contains a Python backend. This deployment builds only the Next.js project.
5. Open the production link in a signed-out browser and on a phone. Verify judges can access the intended public demo. Keep private previews and internal workspaces protected.

## 2. Verify before presenting

| Check | Expected result for the December 22 capture |
|---|---|
| / | Select Software and Hardware. Verify the monthly chart, publisher link and ten role destinations. |
| /login | Public build offers sample workspaces. Private build uses the identity provider. |
| /simulation | Illustrative report with shareable filters |
| /benchmark | 3,100,000 synthetic applications, 1,000,000 distinct applicants, 100,000 jobs |
| Filter by month and source | Charts update. Reset filters restores 3,100,000 |
| Integrity | Zero invalid links, missing histories and jobs without a team |
| Performance | 12 queries, five measured runs each, selectable p50, p95 and p99 |
| Slowest observed query | Recruiter job counts, about 73.05 seconds at p95 |

Describe this as a dated PostgreSQL benchmark with synthetic records. The application target is 62% complete. Five runs provide only preliminary tail estimates. The source generator assigns every joined row to campus, so avoid claiming campus is the best recruiting channel.

## 3. Publish updated results

The public report uses frontend/app/benchmark/results.json. Only synthetic aggregate data belongs there. Local captures, credentials, database archives and application records must stay out of the deployment.

When the dataset changes, run these commands from the repository root in PowerShell on the benchmark machine. Refreshing evidence is optional for the first deployment.

~~~powershell
python benchmarks/local_report.py --runs 5
npm.cmd --prefix frontend run build
git diff --stat -- frontend/app/benchmark/results.json
~~~

Wait for all 12 timings before building. The build checks that capture timestamps agree, totals reconcile and percentiles match the samples. Review and commit the updated results file with the relevant code, then push through the team's normal Git workflow. Verify the preview before merging to main. See [Vercel Git deployments](https://vercel.com/docs/deployments/git).

## 4. Enable authenticated workspaces later

The public benchmark stays available at /benchmark. With the API origin configured, select **Sign in** or a role on / to open /login. Keep the root callback URL unchanged. The authenticated app handles identity returns and shared reports there. Use a separate staging project or stable preview domain to test first.

1. Deploy FastAPI on a host that can reach the shared integration PostgreSQL instance privately. Give Vercel a reachable HTTPS API endpoint. A laptop loopback address cannot serve this purpose.
2. Follow the [API handoff](#api-handoff) below. On the **backend only**, configure DATABASE_URL for the restricted talentra_app role and set OIDC_ISSUER, OIDC_AUDIENCE, OIDC_JWKS_URL and OIDC_BROWSER_CLIENT_ID. Next.js bundles its browser client. Follow [team access](team_access.md) for account linking and role grants.
3. Register the exact frontend origin with the identity provider. For a domain such as talentra.example.org the redirect URI is https://talentra.example.org/ including the trailing slash. Allow the browser origin for discovery and token exchange. Keep the existing /analytics callback if the FastAPI dashboard also needs it.
4. In the dashboard project's **Settings → Environment Variables**, set TALENTRA_API_ORIGIN to the trusted HTTPS API origin, for example https://api.example.org. Omit paths and credentials. Scope it to the intended environment and redeploy. See [Vercel environment variables](https://vercel.com/docs/environment-variables).
5. Run the [workspace checks](#workspace-checks) below. Sign in and check /api/v1/me. Open an authorized workspace and verify /api/v1/analytics/overview responds with the requested tenant. Check revoked membership, a foreign tenant, recruiter assignments and expired sessions. Confirm denied requests clear the previous data.
6. Validate API latency and resolve the slow recruiter query before client release. The benchmark page remains a public snapshot even after sign-in is enabled. Keep client data exclusively behind authorized backend routes.

## API handoff

The release engineer builds from a reviewed checkout. Use a Python 3.11 or newer virtual environment. Run from the repository root.

```sh
python -m pip install "./backend[dev]"
python scripts/package_api.py
```

The command checks the wheel contents against the Python modules under `backend/app` and prints the SHA-256 digest. Record the digest and Git revision together. Transfer the wheel from `backend/dist` through the team's approved artifact channel. It contains no demo data, database dump or frontend. Dependencies install separately. Retain the previous verified wheel and dependency versions for rollback.

The API operator installs the wheel into a clean Python environment. Adjust the filename to the verified artifact. Configure environment values through the host's secret store. Set `APP_ENV=staging` for the integration service. Use an HTTPS issuer and key endpoint. The issuer must match the linked identity exactly. The only plain HTTP key service supported is a loopback fixture in development. Keep private values off command lines.

```sh
python -m pip install talentra_backend-0.1.0-py3-none-any.whl
python -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --no-access-log
```

The example assumes a TLS reverse proxy on the same host. For a managed runtime use its required internal interface and port. Keep PostgreSQL on a private network. The API needs the approved restricted runtime role and migrations through V031. The package never runs migrations or provisions users.

## Workspace checks

From a machine authorised to reach both staging origins, replace the two example hosts and run from the repository root.

```sh
python scripts/check_workspace.py --site https://staging.example.org --api https://api-staging.example.org
```

The command uses anonymous GET requests. It compares the public sign-in configuration, checks request IDs and `no-store`, and expects the private personal, workspace-directory, overview and progression routes to return authentication errors. It rejects redirects and never prints response bodies. Keep deployment protection enabled. A redirect to an access gateway means the runner cannot verify the application from that network.

| Direct API endpoint | What a 200 establishes |
| --- | --- |
| `/health/live` | The API process responds. |
| `/health/ready` | A read-only transaction passes the existing runtime-role and row-security checks. |
| `/health/workspace` | The browser configuration is present, the same database checks pass and the role can execute the V031 workspace directory function. |

### Monitor private deployments

Add `--json` to the command above on an approved runner. It produces one UTC sample with nine independent results and elapsed milliseconds. Exit 0 means all checks passed, 1 means at least one failed and 2 indicates invalid arguments. Keep separate streams per environment and release. Set a runner deadline and track missing or malformed samples as monitoring gaps. The command does not schedule itself.

| Failing checks | First investigation |
| --- | --- |
| `live` | Check API reachability from the runner, routing and process logs. |
| `ready` and `workspace` with `live` passing | Check database connectivity, runtime role and RLS checks. |
| `workspace` alone | Inspect browser configuration and the directory function privilege. |
| `site_settings` with `api_settings` passing | Compare deployed proxy routing and sign-in settings. |
| Any of `me`, `directory`, `overview`, `progression` | Hold the release. Confirm anonymous access returns the expected 401, especially if a route returned 200. |

These timings include network time. Track signed-in availability separately. Operations still needs to approve a sampling interval, alert routing and maintenance policy, then demonstrate outage detection and recovery on staging.

Use the workspace endpoint as a deployment check. It does not contact the identity provider, validate all migrations or test a user's grants. A deployment owner must still run the [two-session access check](team_access.md#check-a-shared-hiring-report) with an approved tenant and verify the provider redirect. Save the site and API revisions, check time, role, expected result and outcome without tokens or tenant records. The public synthetic demo intentionally has no workspace API.

## Troubleshooting and rollback

| Symptom | Action |
|---|---|
| Build cannot find package.json | Set Root Directory to frontend |
| Missing benchmark release | Check the deployed Git commit contains frontend/app/benchmark/results.json |
| Old figures or file picker | Confirm the active project, domain, branch and commit. Visit /benchmark on the Next.js project |
| Sign-in missing | Check the API origin environment scope, redeploy and verify /auth/browser |
| Login loops or returns 403 | Verify callback URI, identity mapping, active membership and role grants |
| Judges see a Vercel sign-in page | Check the shared URL and the public demo project's deployment protection |

If a release fails, use the project's Deployments page to restore the last known good deployment following [Vercel's rollback guide](https://vercel.com/docs/instant-rollback). Check both routes again. Frontend rollback does not undo database changes.
