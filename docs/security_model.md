# Talentra security and tenant-isolation model

## Threats addressed

- Recruiter from one tenant reads candidates or jobs outside assigned resources.
- Consultant reads candidates before accepting a specific sourcing engagement.
- University/TPO sees applications without candidate approval.
- Candidate-blocked employer/recruiter/consultant continues to discover that candidate.
- API bug leaks tenant context through pooled database connections.
- Wallet retries double-charge or a modified request reuses a prior idempotency key.
- Two accepted gigs overlap for the same worker or exceed request capacity.
- Platform operator gets permanent unrestricted access to identifiable candidate PII.
- A normal API connection updates immutable history or bypasses protected workflow functions.

## Layered controls

| Layer | Control | Enforced where |
|---|---|---|
| Authentication | OIDC/JWT or equivalent; verify signature/issuer/audience/expiry | Backend authentication middleware (not implemented by SQL) |
| Membership | Active user-to-tenant membership | `tenant.tenant_membership` + security helper |
| Role | Tenant role grants with revoke timestamp | `tenant.tenant_role_grant` + `security.has_tenant_role()` |
| Resource assignment | Active recruiter-to-job assignment | `recruitment.job_team_member` + RLS helper |
| Candidate consent | Purpose, tenant, grant, expiry, revoke | `profile.candidate_access_grant` |
| Application projection | Candidate-approved target-tenant grant | `recruitment.application_visibility_grant` |
| Blocklist | Candidate can block user or organisation | `profile.blocked_party` + profile access checks |
| Row isolation | Tenant predicates and resource predicates | PostgreSQL RLS policies |
| Column privacy | Limited candidate profile columns / reduced discovery view | SQL column grants and `profile.v_candidate_discovery` |
| Audit | Sensitive action event records | `security.audit_event`, access event tables |
| Operator access | Short-lived reason-coded break-glass | `security.open_platform_access()` / `close_platform_access()` |
| Accounting | Row locks + idempotency + immutable ledger | `billing.debit_wallet()` / controlled credit function |
| Gig integrity | Atomic capacity update + time exclusion | `gig.accept_gig_application()` + GiST exclusion constraint |
| Licence/device | Lock licence, count active seats/devices | `licensing.allocate_seat()` / `licensing.open_user_session()` |

## Request context sequence

1. Verify the token signature, issuer, audience and time claims. One verifier per API process caches the provider's public key set. Each request still verifies its token and resolves the account again.
2. Open the request transaction. GET requests use repeatable read and read-only mode. Check the runtime login, ownership, row security, history privileges and absence of leftover actor, workspace or emergency access context before any identity lookup.
3. Resolve the exact OIDC issuer and subject through `security.resolve_external_identity()`. Check current membership for staff requests. Only the dedicated personal candidate and gig worker routes use the V018 profile exceptions.
4. Call `security.set_request_context(user_id, tenant_id)` inside this transaction. IDs supplied by a browser are selectors only.
5. Run parameterized SQL. On validation or database failure, roll back. Finish the transaction before returning success to the browser.

V031 introduces [personal workspace discovery](backend_integration.md#workspace-directory) after identity resolution, before choosing a tenant. The directory function obtains the caller from the personal transaction, accepts only a staff role code and returns IDs and names for active matching grants. It has a fixed catalog search path and no default public execution. Ordinary tenant table reads still require workspace context. The caller must pass fresh membership and resource checks after choosing a workspace. Include future grants, ended memberships and deleted tenants in the release review.

The API requires the restricted `talentra_app` login, including on pooled connections. It refuses privileged flags, direct ownership of application tables and stale context. It checks active row security on ten sensitive relations and denies direct update, delete or truncate privileges on audit, wallet and application history. These checks cover the runtime boundary. Test the actual policy outcomes separately with positive and negative actors. The owner-operated rollback runner uses a different connection and cannot prove the deployed login.

FastAPI 0.121 introduced function-scoped dependency cleanup. New installs use this scope for database sessions, so a commit failure can still change the HTTP response. See [FastAPI dependency lifetime](https://fastapi.tiangolo.com/advanced/advanced-dependencies/). The original 0.116 QA environment already performs cleanup before delivery. Upgrade any 0.118 through 0.120 installation before starting this API.

Example:

```sql
BEGIN;
SELECT security.set_request_context(:verified_user_id, :authorized_tenant_id);
SELECT id, title FROM recruitment.job_requirement ORDER BY published_at DESC LIMIT 20;
COMMIT;
```

The context function is a server-side contract. It does not validate an external JWT. If an attacker obtains unrestricted SQL access using the API database credential, they could forge application context; therefore the app role must remain private to the trusted backend, SQL injection must be prevented, and credentials must be rotated after exposure.

## Runtime role rules

- `talentra_app`: private API runtime; no table ownership, no superuser, no `BYPASSRLS`, no DDL privileges.
- `talentra_worker`: private background worker for queues; not exposed to clients.
- migration owner: isolated operator/CI credential; only role allowed to apply schema DDL.
- Neon project owner: only for branch/project administration; not used by the running API.
- `talentra_app` may insert operational `security.error_event` rows but cannot read, update, or delete them. Error messages and metadata must be redacted before insert; do not log credentials, tokens, raw identity values, or unbounded request bodies.

The app role does not receive direct wallet-ledger writes, session/device writes, audit-history mutation, gig-assignment insertion or wallet-credit execution. Those are controlled through functions or trusted workers.

## Candidate privacy rules

- `profile.candidate_profile` is canonical and globally person-owned; it is not automatically visible to every tenant.
- Discovery view omits contact details and date of birth.
- Employer/recruiter view requires a live purpose grant and a valid relationship to the tenant/job.
- Recruiter requires a currently active job assignment.
- Consultant requires a specifically accepted sourcing engagement and a sourced-candidate relationship.
- University/TPO application visibility is limited to an explicit application grant. Campus placement eligibility additionally requires an active university affiliation and live placement-purpose consent; revoked consent and candidate blocks hide the record (V022).
- Active blocks override ordinary sharing relationships.
- Platform break-glass is temporary and audited; this implementation excludes general platform-admin access to candidate PII.
- The live analytics endpoint emits aggregates only, checks an allowed workspace role, and does not return candidate identifiers or profile fields. Its registered-candidate metric represents active workspace affiliations, not global account signups.

## Limits / production hardening still needed

- Confirm that all security-definer function owners are dedicated non-login roles and that untrusted roles cannot create objects in their search paths.
- Restrict access to `app.*` GUC-setting functions to trusted backend connections; use a stronger verified-context design if exposing direct SQL clients or a third-party PostgREST endpoint.
- Add dedicated, narrow functions for every workflow that needs privileged writes rather than broad table grants.
- Add immutable audit retention, encryption/key management, deletion/anonymisation workflows, consent-purpose catalogues, data-residency controls and legal review before launch.
- `security.error_event` currently relies on least-privilege grants rather than RLS. If additional runtime roles or tenant-visible error reporting are introduced, add a reviewed policy/migration rather than granting broad table reads.
- Add automated policy tests for every actor/resource pair and negative access case.

## Placement sharing in V027

The campus report requires an active university membership with the placement officer or tenant admin role. Its queries require a current student affiliation, active profile and application grants for placement support, and an unblocked reader. Only grouped counts and drive details are returned. Application reads retain employer ownership and the existing audited platform exception.

The student may list their linked institutions using authenticated identity. Each change uses the selected institution as transaction-local context and derives ownership from the actor. Definer functions use qualified names with a fixed catalog search path. The runtime role cannot call the internal application retirement helper or the prior visibility writer directly on V027. A stale grant version fails before mutation. A successful revocation invalidates the profile grant and all application grants for that placement relationship in one audited transaction. Other purposes and employer records are untouched. Existing snapshots require a refresh. The rollback and lock tests still require execution on an approved disposable database.

## Screening responses in V028

The runtime role can call recruitment.attach_screening_form with an ordered JSON array. The function uses a fixed catalog search path, checks the creator, tenant and assignment, and requires the job row to have been inserted by the current transaction. A restrictive policy binds each submitted question to the application job. Private responses remain outside placement visibility. The owner can read their answers in the employer workspace. Staff require the matching relationship, job application grant and block check. The existing audited platform exception remains.

The recruiter review operation checks the active recruiter mapping, assignment and application version. It rejects withdrawn applications and self-review. The audit resource is the application ID. Prompts, selections, free text and the cover note are excluded from the log. Successful responses are marked no-store. After two minutes the browser removes the displayed answers. A subsequent review repeats the access checks.

## Gig provider access in V029

The API role can read participant-scoped fulfilment references and execute two worker or requester helpers. It cannot modify provider amounts or call provider functions. The decision function verifies ownership or an active administrative role inside the authenticated workspace. It locks the application and request before changing state. The worker helper returns only the authenticated worker's schedule and available action.

The provider functions are revoked from PUBLIC. Qualification uses the actual database session login and the tenant binding. Keep provider logins separate from owners, browser users and API roles. The handoff includes internal IDs and shift times. Store the normalized provider snapshot and its SHA-256 digest in the inbox. The reference hash covers that normalized snapshot. Transport authentication and signature checks belong to the adapter. No binding, provider login or adapter is installed by the migration.

## Personal contact changes in V030

The profile owner is derived from the authenticated user. No request-supplied owner is accepted. The primary phone mutation locks that profile, then checks contact ID and row version. A restrictive policy prevents direct primary phone changes under the runtime role. Column grants exclude verification and version fields. Number, owner, contact type or number-country changes reset contact verification. Account phone changes clear the login verification timestamp separately.

A save defaults to private even when replacing a previously shared number. An explicit removal deletes only the owner's matching primary phone. A personal activity event records the actor, profile and operation without a phone number. The API cannot rewrite that activity. The existing relationship and block checks continue to govern explicitly shared contacts. Contact values are personal data. Keep retention, verification delivery and country-specific validation beyond the documented India rule subject to operational review.
