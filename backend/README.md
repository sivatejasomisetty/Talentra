# Backend README

## Setup
```bash
cd backend
npm ci  # browser tests and optional legacy /analytics dashboard
python -m pip install -e ".[dev]"
cp .env.example .env
# Edit .env with talentra_app pooled Neon URL and OIDC settings
uvicorn app.main:app --reload
```

## Notes
- Ordered SQL migrations through V031 are the authoritative schema source.
- For a Python-only deployment alongside Next.js see the [wheel handoff](../docs/vercel_deployment.md#api-handoff) and [workspace checks](../docs/vercel_deployment.md#workspace-checks). The wheel serves sign-in configuration without backend Node modules. The legacy HTML dashboard requires the source checkout.
- Never call `Base.metadata.create_all()` or run Alembic against Talentra tables.
- Never connect the runtime API using `neondb_owner`.

## Connected hiring

Public sample decisions stay in browser memory and reset on sign-out or reload. The connected Next.js build must use the private API origin, the restricted runtime role and the existing OIDC flow. Choose Workspace admin to publish. The employer must be verified and its recruiter must have active organisation and tenant memberships and the recruiter role. The employer admin view can inspect hiring activity. Publication requires tenant admin rights because RLS restricts team mapping visibility.

The current API scopes tenant operations to one supplied workspace ID. GET /api/v1/tenants confirms the selected membership only. It cannot discover other memberships. External candidates use the existing V018 candidate exception on job discovery and their own application routes. They cannot access staff reports through that exception. Global profile edits submit name, headline and summary together, without a tenant header. Accounts must already have a candidate profile. Applications accept existing questionnaires with text, yes/no, single-choice and multiple-choice answers. The API validates required sections and questions against the selected job. Invalid answers roll back the submission. See [screening rules](../docs/backend_integration.md#screening-answers). A second submission is refused until a reapplication rule is agreed.

The recruiter queue requires an active company mapping, job assignment, current application grant and candidate access. Changes require the last seen row version. Joining acquires a transaction advisory lock per job before checking capacity. All writers must use the same lock for this to prevent overfill. Submission, withdrawal, publication, assignment and stage changes add audit events in the same transaction. The offered-to-joined step mirrors V010 and does not establish a separate offer acceptance.

## Checks

Run `python -m pytest -q` from backend. Run `node backend/tests/hiring.cjs` from the repository root against a local Next.js development process on port 3184 started in API mode. The test intercepts network calls and uses a temporary fixture issuer. It exercises UI behavior without contacting a real identity provider.

The local [verification runner](../docs/gate_review.md) includes a Hiring lifecycle check for the approved V026 demo fixture. It uses the API handlers under the runtime role, verifies the six status events and eight audit records, rolls back and checks that the job disappeared. This is separate from browser or identity-provider verification.

## Readiness and request safety

`/health/live` reports process liveness. `/health/ready` checks the actual API database login and transaction guard. The same guard runs on the request connection before identity resolution. A 503 requires investigation of connectivity, runtime grants, role ownership, row security or a contaminated pool. Keep the API on the restricted login. See the [security model](../docs/security_model.md#request-context-sequence).

New installs require FastAPI 0.121 or later. Run `python -m pytest -q tests/integration/test_request_lifecycle.py` inside `backend` for signed token and transaction tests. They create an ephemeral local public-key endpoint and use a database test double. No external provider, account or persistent key is involved. For a deployed check, configure the approved runtime through the server's secret store and run `tests/integration/test_db_health.py` with `RUN_LIVE_DB_TESTS=1`. This verifies database readiness only. A real login, membership revocation and a permitted action still need separate verification.
