# Talentra hiring dashboard

Use this folder as the Vercel project root. Run npm ci, npm run build and npm start. For development use npm run dev. The default page at / shows labelled synthetic data. The separate operations dashboard remains in benchmarks/analytics_dashboard.html.

For authenticated use, configure TALENTRA_API_ORIGIN at build time with the trusted HTTPS FastAPI origin. Rebuild after changes. Next forwards /auth/browser, /api/v1/me and /api/v1/analytics/overview. Keep PostgreSQL and provider credentials in FastAPI. Register the exact frontend root URL including trailing slash as an additional OIDC callback. Configure the public browser client, identity links, memberships and role grants as described in docs/team_access.md. This view covers hiring analytics. Personal counts appear after sign-in. Use #overview, #sources, #activity, #demand or #jobs to link to a report. Each recipient still needs access.

Test the production preview with npm start -- -H 127.0.0.1 -p 3147 and run node backend/tests/next-dashboard.cjs from the repository root with the backend browser test dependencies installed. Before release verify actual login, revoked membership, recruiter scope, tenant switching and API latency against the approved integration environment.
