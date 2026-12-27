from collections.abc import Generator
from uuid import UUID

from fastapi import Depends, Header, Request, __version__ as fastapi_version
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.auth.identity import resolve_internal_user_id
from app.auth.oidc import OIDCTokenVerifier
from app.auth.principal import Principal
from app.core.exceptions import AuthenticationError, AuthorizationError
from app.db.context import set_request_context
from app.db.session import transaction_scope


def get_token_verifier(request: Request) -> OIDCTokenVerifier:
    return request.app.state.token_verifier


def get_current_principal(
    authorization: str | None = Header(default=None),
    verifier: OIDCTokenVerifier = Depends(get_token_verifier),
) -> Principal:
    if not authorization or not authorization.startswith("Bearer "):
        raise AuthenticationError("Missing Bearer token")
    token = authorization.removeprefix("Bearer ").strip()
    if not token:
        raise AuthenticationError("Empty Bearer token")
    return verifier.verify_bearer_token(token)


def get_requested_tenant_id(x_tenant_id: str | None = Header(default=None)) -> UUID | None:
    if not x_tenant_id:
        return None
    try:
        return UUID(x_tenant_id)
    except ValueError as exc:
        raise AuthenticationError("Invalid X-Tenant-Id header") from exc


def get_db_session(
    request: Request,
    principal: Principal = Depends(get_current_principal),
    tenant_id: UUID | None = Depends(get_requested_tenant_id),
) -> Generator[Session, None, None]:
    yield from _scoped_session(request, principal, tenant_id, candidate=False)


def get_candidate_session(
    request: Request,
    principal: Principal = Depends(get_current_principal),
    tenant_id: UUID | None = Depends(get_requested_tenant_id),
) -> Generator[Session, None, None]:
    """Only for the candidate's published-job and own-application routes."""
    yield from _scoped_session(request, principal, tenant_id, candidate=True)


def get_worker_session(
    request: Request,
    principal: Principal = Depends(get_current_principal),
    tenant_id: UUID | None = Depends(get_requested_tenant_id),
) -> Generator[Session, None, None]:
    """Only for public gig discovery and the worker's own records."""
    yield from _scoped_session(request, principal, tenant_id, candidate=False, worker=True)


def _scoped_session(request, principal, tenant_id, *, candidate, worker=False):
    session_factory = getattr(request.app.state, "session_factory", None)
    with transaction_scope(session_factory, read_only=request.method == "GET") as session:
        user_id = principal.internal_user_id or resolve_internal_user_id(
            session, principal.issuer, principal.subject
        )
        workspace = tenant_id or principal.tenant_id
        if worker:
            if not workspace or not session.execute(
                text("SELECT security.is_gig_worker_account(:actor)"), {"actor": user_id}
            ).scalar_one():
                raise AuthorizationError("Active worker profile and workspace required")
        elif candidate:
            # V018 permits an external candidate in a job owner's workspace.
            # Never reuse this branch for staff, reporting or membership requests.
            if not workspace or not session.execute(
                text("SELECT security.is_candidate_account(:actor)"), {"actor": user_id}
            ).scalar_one():
                raise AuthorizationError("Candidate profile and job workspace required")
        elif workspace and not session.execute(
            text("SELECT security.is_tenant_member(:workspace, :actor)"),
            {"workspace": workspace, "actor": user_id},
        ).scalar_one():
            raise AuthorizationError("Active workspace membership required")
        set_request_context(session, user_id, workspace)
        yield session


def session_dependency(provider):
    # On older installations (including the original QA laptop) teardown
    # already happens before delivery. 0.118–0.120 cannot guarantee that.
    version = tuple(int(part) for part in fastapi_version.split(".")[:2])
    if version < (0, 118):
        return Depends(provider)
    if version < (0, 121):
        raise RuntimeError("Upgrade FastAPI to >=0.121 for transaction-safe responses")
    return Depends(provider, scope="function")


STAFF_SESSION = session_dependency(get_db_session)
CANDIDATE_SESSION = session_dependency(get_candidate_session)
WORKER_SESSION = session_dependency(get_worker_session)
