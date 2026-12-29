"""AC-010 and AC-011. All permissions and rows are synthetic fixtures."""
from dataclasses import replace
from datetime import datetime, timedelta, timezone
from unittest.mock import Mock
from uuid import UUID

import pytest

from scripts.market_intake import FIELDS, Permission, Scope, preview

NOW = datetime(2026, 12, 1, tzinfo=timezone.utc)
SCOPE = Scope(UUID(int=1), "fixture", "monthly")
GRANT = Permission(SCOPE, "test-owner", "test-contract", "test-basis",
                   "industry_monthly_index", FIELDS, 7, NOW + timedelta(days=30))
ROW = dict(source_record_id="row1", industry="Software", month="2026-11", index_points=100)


@pytest.mark.parametrize("grant", [
    None, replace(GRANT, owner=" "), replace(GRANT, contract=""), replace(GRANT, lawful_basis=None),
    replace(GRANT, fields=FIELDS - {"month"}), replace(GRANT, fields=FIELDS | {"name"}),
    replace(GRANT, purpose="profiles"), replace(GRANT, retention_days=True),
    replace(GRANT, retention_days=0), replace(GRANT, valid_until=NOW),
    replace(GRANT, valid_until=NOW.replace(tzinfo=None)),
    replace(GRANT, scope=replace(SCOPE, tenant=UUID(int=2))),
    replace(GRANT, scope=replace(SCOPE, product="other")),
    replace(GRANT, scope=replace(SCOPE, provider="other")),
])
def test_refuse_before_read(grant):
    read = Mock()
    with pytest.raises(PermissionError):
        preview(SCOPE, "first", read, now=NOW, permission=grant)
    read.assert_not_called()


def test_reconcile_and_replay_without_extending_retention():
    rows = [ROW, dict(ROW, name="prohibited-value"), dict(ROW, source_record_id="row2"),
            dict(ROW, index_points=110), dict(ROW, source_record_id="row2", month="2026-10"), ROW]
    first = preview(SCOPE, "first", lambda: rows, now=NOW, permission=GRANT)
    assert first.source_count == len(first.staged) + len(first.rejected) == 6
    assert first.rejected == ((2, "field_set"), (3, "duplicate_cell"),
                              (4, "conflicting_record"), (6, "duplicate_record"))
    assert "prohibited-value" not in repr(first)
    assert all(r.delete_by == NOW + timedelta(days=7) and r.permission == GRANT
               and r.batch == "first" for r in first.staged)
    for batch in ("first", "retry"):
        replay = preview(SCOPE, batch, lambda: rows, now=NOW + timedelta(days=1),
                         permission=GRANT, previous=first.staged)
        assert replay.source_count == len(replay.rejected) == len(rows)
        assert not replay.staged


@pytest.mark.parametrize("scope", [replace(SCOPE, tenant=UUID(int=2)),
                                    replace(SCOPE, provider="other")])
def test_isolate_source_keys_and_cap_retention(scope):
    first = preview(SCOPE, "first", lambda: [ROW], now=NOW, permission=GRANT)
    limit = NOW + timedelta(hours=3)
    other = preview(scope, "first", lambda: [ROW], now=NOW, previous=first.staged,
                    permission=replace(GRANT, scope=scope, valid_until=limit))
    assert other.staged[0].delete_by == limit


@pytest.mark.parametrize("update,reason", [
    ({"index_points": True}, "index_points"), ({"index_points": -1}, "index_points"),
    ({"month": "2026-13"}, "month"), ({"month": "2027-01"}, "month"),
    ({"industry": "unknown"}, "industry"), ({"source_record_id": "x@example.test"}, "record_id"),
])
def test_bad_fields_do_not_reserve_keys(update, reason):
    result = preview(SCOPE, "first", lambda: [None, dict(ROW, **update), ROW],
                     now=NOW, permission=GRANT)
    assert result.rejected == ((1, "field_set"), (2, reason))
    assert len(result.staged) == 1
