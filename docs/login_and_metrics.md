# Sign-in and metric checks

## Local demonstration

Open /login in a build made without TALENTRA_API_ORIGIN. The Student and Placement officer samples share a simulated permission during role switching. Sign out or reload to reset it. No user is created. No access token, session cookie, real email or database membership is involved.

For password testing, build once and run the local launcher from an interactive PowerShell window in the repository root. Stop any previous server using port 3171 first.

~~~powershell
Push-Location frontend
npm.cmd ci
npm.cmd run build
Pop-Location
python scripts/local_login.py
~~~

Choose a disposable password at the hidden prompt. It is shared by these local fixtures for that process only. Visit http://127.0.0.1:3171/login and choose a role. The form supplies its test email. Stop with Ctrl+C. Do not set TALENTRA_DEMO_PASSWORD on a hosted service. Without this variable the sample opens with one click. Password checking is disabled on Vercel and when an API origin is configured.

| View | Sample address | Connected experience |
|---|---|---|
| Recruiter | recruiter@talentra.test | Assigned jobs, application review and versioned stage changes |
| Candidate | candidate@talentra.test | Employer job search, applications, withdrawal and global profile editing |
| Student | student@talentra.test | Manage placement sharing with affiliated universities |
| Gig worker | gig-worker@talentra.test | Personal gig assignment count |
| Employer admin | employer-admin@talentra.test | Authorized workspace reports |
| Placement officer | placement-officer@talentra.test | Review distinct students, shared applications and per-drive results |
| Workspace admin | tenant-admin@talentra.test | Authorized workspace reports |
| Consultant | consultant@talentra.test | Dedicated live dashboard pending |
| Billing admin | billing-admin@talentra.test | Dedicated live dashboard pending |
| Platform admin | platform-admin@talentra.test | Dedicated live dashboard pending |

## Connected launch checks

Follow [deployment instructions](vercel_deployment.md). Set TALENTRA_API_ORIGIN before building. Both / and /login use the external identity provider with the existing root callback. The selected role is a navigation preference. FastAPI and PostgreSQL determine permissions. Test real identity mappings and denials on an approved development environment before launch. Verify that ending the local session clears the view. The provider may retain its own session.

The public simulation, schema snapshot and synthetic benchmark are still directly accessible. The technical checks live under /benchmark. Review these public assets before a customer deployment. No live data should be embedded in the files.

## Metric definitions

- Submission dates use UTC. Monthly activity covers the current month and 11 previous months. Recent workspace activity uses a rolling 30-day window. The benchmark uses UTC calendar days through its capture date.
- Application counts measure submissions. Distinct applicants and applicants with at least one currently joined application are separate counts. Neither implies a payroll hire.
- Joined rate uses currently joined applications divided by submissions for the selected period and source or category. Filtering the headline by status leaves the source-period denominator unchanged. A missing denominator displays no rate.
- Funnel milestones are simulated, cumulative and decreasing. The status chart is mutually exclusive. Median days to first join uses the earliest recorded join per application with that event.
- Active affiliations count people, independent of application totals. Activity groups currently active affiliations by creation month. Published job breakdowns exclude unpublished jobs. Cities and skills are top-ten lists. A job can require multiple skills.
- Technical checks apply to the saved benchmark as a whole. Timings are database execution measurements on that snapshot. Retest Q05 and the authenticated overview on production-like data before promising response times.

Run node frontend/analytics-check.mjs, node --test frontend/release.test.mjs and node backend/tests/login.cjs after a demo build. The login test starts a temporary loopback server on port 3172 with a random test value. Run the Studio and dashboard browser suites against a running demo server using TEST_ORIGIN.
