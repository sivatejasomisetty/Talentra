from uuid import UUID

from sqlalchemy import text
from sqlalchemy.orm import Session


def set_request_context(session: Session, user_id: UUID, tenant_id: UUID | None) -> None:
    """Set transaction-local PostgreSQL request context via security.set_request_context()."""
    session.execute(
        text("SELECT security.set_request_context(:user_id, :tenant_id)"),
        {"user_id": str(user_id), "tenant_id": str(tenant_id) if tenant_id is not None else None},
    )
