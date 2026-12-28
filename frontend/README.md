# Talentra hiring dashboard

See the [Vercel deployment guide](../docs/vercel_deployment.md) for publishing the public benchmark, enabling sign-in and rolling back a release.

Use this folder as the Vercel project root. Run npm ci, npm run build and npm start. For development use npm run dev. Both builds open at / with published market indicators and ten role links. /login opens a labelled sample on public builds and starts organisation sign-in on API builds. /simulation and /benchmark remain public, synthetic reports. The separate operations dashboard remains in benchmarks/analytics_dashboard.html.

For authenticated use, configure TALENTRA_API_ORIGIN at build time with the trusted HTTPS FastAPI origin. Rebuild after changes. Next forwards /auth/browser, /api/v1/me and /api/v1/analytics/overview. Keep PostgreSQL and provider credentials in FastAPI. Register the exact frontend root URL including trailing slash as an additional OIDC callback. Configure the public browser client, identity links, memberships and role grants as described in docs/team_access.md. This view covers hiring analytics. Personal counts appear after sign-in. Use #overview, #sources, #activity, #demand or #jobs to link to a report. Each recipient still needs access.

Test the production preview with npm start -- -H 127.0.0.1 -p 3147 and run node backend/tests/next-dashboard.cjs from the repository root with the backend browser test dependencies installed. Before release verify actual login, revoked membership, recruiter scope, tenant switching and API latency against the approved integration environment.

## Benchmark publishing

The build includes app/benchmark/results.json, a public release of aggregate synthetic counts and timings. The interactive report renders immediately. It has no file picker. Keep real tenant data out of this release.

To update the report, run python benchmarks/local_report.py --runs 5 from the repository root against the isolated synthetic database. In frontend run npm run build. prepare-report.mjs checks timestamps, totals and percentiles and writes only the published fields. Include the updated results.json with the deployment. A Vercel build without local captures uses the checked-in release. The page date refers to the database snapshot. Later database changes require a new release. Workspace data continues to use the authenticated FastAPI endpoint.
