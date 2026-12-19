from typing import Protocol
from uuid import UUID

from sqlalchemy.orm import Session

from app.auth.principal import Principal


class TokenVerifier(Protocol):
    def verify_bearer_token(self, token: str) -> Principal:
        """Verify an incoming bearer token and return a Principal."""


class IdentityResolver(Protocol):
    def resolve_internal_user_id(self, session: Session, issuer: str, subject: str) -> UUID:
        """Map an external OIDC (issuer, subject) to an internal identity.user_account.id."""
