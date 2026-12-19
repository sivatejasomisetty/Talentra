from dataclasses import dataclass
from uuid import UUID


@dataclass(frozen=True)
class Principal:
    issuer: str
    subject: str
    email: str | None = None
    internal_user_id: UUID | None = None
    tenant_id: UUID | None = None
