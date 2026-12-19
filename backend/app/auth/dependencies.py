from collections.abc import Generator
from uuid import UUID

from fastapi import Depends, Header, Request
from sqlalchemy.orm import Session

from app.auth.oidc import OIDCTokenVerifier
from app.auth.principal import Principal
from app.core.config import Settings, get_settings
from app.core.exceptions import AuthenticationError
from app.db.context import set_request_context
from app.db.session import transaction_scope


def get_token_verifier(settings: Settings = Depends(get_settings)) -> OIDCTokenVerifier:
    return OIDCTokenVerifier(settings)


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
    if principal.internal_user_id is None:
        raise AuthenticationError("External identity is not mapped to an internal Talentra user")
    session_factory = getattr(request.app.state, "session_factory", None)
    with transaction_scope(session_factory) as session:
        set_request_context(session, principal.internal_user_id, tenant_id or principal.tenant_id)
        yield session
