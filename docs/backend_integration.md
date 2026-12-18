# Backend integration contract

## Authentication and tenant context

The API owns external authentication. It must verify the token (signature, issuer, audience, expiry and any required claims), resolve the local `identity.user_account.id`, validate an active tenant membership or the candidate's permitted public marketplace path, and only then set transaction-local DB context.

Never accept `user_account_id`, `tenant_id`, role names or `candidate_profile_id` from the browser as authorization proof. They may be request selectors, but the backend must independently verify access from the authenticated session and database.

## Example Python / psycopg 3 transaction

```python
from uuid import UUID
import psycopg


def list_assigned_jobs(
    dsn: str,
    verified_user_id: UUID,  # obtained from server-side token verification
    authorized_tenant_id: UUID,  # validated by the API
) -> list[dict]:
    with psycopg.connect(dsn) as conn:
        with conn.transaction():
            # set_request_context uses set_config(..., true), so it is transaction-local.
            conn.execute(
                "SELECT security.set_request_context(%s, %s)",
                (verified_user_id, authorized_tenant_id),
            )
            rows = conn.execute(
                """
                SELECT j.id, j.public_id, j.title, j.job_status_key, j.published_at
                FROM recruitment.job_requirement AS j
                WHERE j.tenant_id = %s
                ORDER BY j.published_at DESC NULLS LAST
                LIMIT 50
                """,
                (authorized_tenant_id,),
            ).fetchall()
            return [
                {"id": str(r[0]), "public_id": r[1], "title": r[2], "status": r[3], "published_at": r[4]}
                for r in rows
            ]
```

The above uses a parameterized query; it assumes the API has already authenticated the user and authorized the selected tenant. The API should connect with `talentra_app`, not with the Neon project-owner credential.

## Suggested API boundaries

| Use case | Database operations / function | Authorization source |
|---|---|---|
| Candidate profile create/update | `profile.candidate_profile` + profile child tables | Candidate self RLS + narrow column grants |
| Public job search | Published `recruitment.job_requirement` | Candidate account and published status |
| Apply to a job | Insert `recruitment.application` | Candidate owns profile; job published; no employer block |
| Recruiter pipeline | `recruitment.application` join job | Active `job_team_member` or employer admin |
| University placement view | `application_visibility_grant` + application | Candidate-created visibility grant and university tenant role |
| Candidate grants application visibility | `recruitment.grant_application_visibility()` | Function checks candidate owns application and active university affiliation |
| Consultant acceptance | `sourcing.respond_to_engagement()` | Invite recipient only; job still open to consultants |
| Consultant submits a candidate | Insert `sourcing.sourced_candidate` | Accepted engagement trigger and block checks |
| Accept gig application | `gig.accept_gig_application()` | Tenant/employer admin, actor context, capacity and time overlap constraints |
| Debit wallet | `billing.debit_wallet()` | Tenant admin, billing admin or allowed recruiter; idempotency key/hash |
| Credit wallet | Verified payment callback via restricted service path | Verify provider signature and final payment state before the database credit operation |
| Allocate licence seat | `licensing.allocate_seat()` | Tenant/billing admin; function locks licence and checks seat cap |
| Open device session | `licensing.open_user_session()` | Authenticated session flow; licence, seat and device cap |
| Send notification | Insert notification request / outbox row | API writes; worker sends and updates delivery status |

## Outbox pattern for external integrations

For an operation that changes Talentra state and must notify a provider, write the business record and `integration.outbox_event` in the same transaction. A worker claims pending rows with `FOR UPDATE SKIP LOCKED`, sends the request with a provider idempotency key, then updates delivery state and retry time. Do not hold a database transaction open while making a slow network call. Store a redacted payload/reference and a hash; do not store raw identity documents or payment-card data in the outbox.

## Important implementation gap

The SQL starter establishes several table and function boundaries, but it does not include a complete backend service, JWT verifier, request validation, signed webhook receiver, worker loop, object-storage integration or provider-specific SDK integration. Those must be implemented and tested in application code before any real user or payment data is used.
