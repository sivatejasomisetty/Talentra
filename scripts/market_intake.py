"""Offline rehearsal for FR-006. No registered sources, network or database writes."""
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
import re
from uuid import UUID

from scripts.market_extract import INDUSTRIES

FIELDS = frozenset({"source_record_id", "industry", "month", "index_points"})
ID = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9_-]{0,95}")


@dataclass(frozen=True)
class Scope:
    tenant: UUID
    provider: str
    product: str


@dataclass(frozen=True)
class Permission:
    scope: Scope
    owner: str
    contract: str
    lawful_basis: str
    purpose: str
    fields: frozenset[str]
    retention_days: int
    valid_until: datetime

    def allows(self, scope, now):
        return (
            self.scope == scope and isinstance(scope.tenant, UUID) and scope.tenant.int != 0
            and all(isinstance(s, str) and s.strip() for s in
                    (scope.provider, scope.product, self.owner, self.contract, self.lawful_basis))
            and self.purpose == "industry_monthly_index" and self.fields == FIELDS
            and type(self.retention_days) is int and 0 < self.retention_days <= 36500
            and isinstance(self.valid_until, datetime) and self.valid_until.utcoffset() is not None
            and self.valid_until > now
        )


@dataclass(frozen=True)
class Observation:
    permission: Permission
    batch: str
    delete_by: datetime
    source_record_id: str
    industry: str
    month: str
    index_points: int


@dataclass(frozen=True)
class Receipt:
    source_count: int
    staged: tuple[Observation, ...]
    # Keep only 1-based row positions and reason codes. Never echo rejected fields.
    rejected: tuple[tuple[int, str], ...]


def invalid(row, current_month):
    if type(row) is not dict or row.keys() != FIELDS:
        return "field_set"
    key = row["source_record_id"]
    if type(key) is not str or not ID.fullmatch(key):
        return "record_id"
    if type(row["industry"]) is not str or row["industry"] not in INDUSTRIES.values():
        return "industry"
    month = row["month"]
    if (type(month) is not str or not re.fullmatch(r"[1-9][0-9]{3}-(0[1-9]|1[0-2])", month)
            or month > current_month):
        return "month"
    points = row["index_points"]
    if type(points) is not int or not 0 < points <= 2147483647:
        return "index_points"


def preview(scope, batch, read_rows, *, permission=None, previous=(), now=None):
    """Call with a trusted permission and prior staged rows, never metadata from the feed."""
    now = now or datetime.now(timezone.utc)
    if (now.utcoffset() is None or not isinstance(permission, Permission)
            or not permission.allows(scope, now)):
        raise PermissionError("Market intake disabled")
    if not isinstance(batch, str) or not ID.fullmatch(batch):
        raise ValueError("Invalid batch identifier")
    now = now.astimezone(timezone.utc)
    month = now.strftime("%Y-%m")
    delete_by = min(permission.valid_until, now + timedelta(days=permission.retention_days))
    records, cells = {}, set()
    for item in previous:
        if item.permission.scope == scope and item.delete_by > now:
            records[item.source_record_id] = (item.industry, item.month, item.index_points)
            cells.add((item.industry, item.month))

    staged, rejected = [], []
    count = 0
    for count, row in enumerate(read_rows(), 1):
        reason = invalid(row, month)
        if not reason:
            key = row["source_record_id"]
            cell = (row["industry"], row["month"])
            value = (*cell, row["index_points"])
            if key in records:
                reason = "duplicate_record" if records[key] == value else "conflicting_record"
            elif cell in cells:
                reason = "duplicate_cell"
            else:
                records[key] = value
                cells.add(cell)
                staged.append(Observation(permission, batch, delete_by, **row))
        if reason:
            rejected.append((count, reason))
    return Receipt(count, tuple(staged), tuple(rejected))
