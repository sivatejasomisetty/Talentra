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
        with transaction_scope(session_factory) as session:
            session.execute(text("SELECT 1"))
    except ServiceUnavailableError:
        raise
    except Exception as exc:
        raise ServiceUnavailableError("Database connectivity check failed") from exc
    return {"status": "ready"}
