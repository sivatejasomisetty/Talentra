from uuid import UUID

from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.exceptions import AuthenticationError


def resolve_internal_user_id(session: Session, issuer: str, subject: str) -> UUID:
    user_id = session.execute(
        text(
            "SELECT security.resolve_external_identity(:issuer, :subject)"
        ),
        {"issuer": issuer, "subject": subject},
    ).scalar_one_or_none()
    if user_id is None:
        raise AuthenticationError("External identity is not linked to an active Talentra account")
    return user_id if isinstance(user_id, UUID) else UUID(str(user_id))
