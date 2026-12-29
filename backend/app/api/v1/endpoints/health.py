from fastapi import APIRouter, Request
from sqlalchemy import text

from app.core.exceptions import ServiceUnavailableError
from app.db.session import transaction_scope

router = APIRouter(prefix="/health", tags=["health"])


@router.get("/live")
def health_live() -> dict[str, str]:
    return {"status": "alive"}


@router.get("/ready")
def health_ready(request: Request) -> dict[str, str]:
    session_factory = getattr(request.app.state, "session_factory", None)
    try:
        with transaction_scope(session_factory, read_only=True):
            pass
    except ServiceUnavailableError:
        raise
    except Exception as exc:
        raise ServiceUnavailableError("Database connectivity check failed") from exc
    return {"status": "ready"}


@router.get("/workspace")
def workspace_ready(request: Request) -> dict[str, str]:
    """Check deployment prerequisites without impersonating a workspace member."""
    unavailable = "Workspace not ready"
    if not request.app.state.browser_configured:
        raise ServiceUnavailableError(unavailable)
    try:
        with transaction_scope(request.app.state.session_factory, read_only=True) as session:
            # transaction_scope already checks the login, RLS and pooled context.
            allowed = session.execute(text("""
                SELECT has_function_privilege(
                    current_user, to_regprocedure('security.my_workspaces(text)'), 'EXECUTE'
                )
            """)).scalar_one()
    except Exception as exc:
        raise ServiceUnavailableError(unavailable) from exc
    if allowed is not True:
        raise ServiceUnavailableError(unavailable)
    return {"status": "ready"}
