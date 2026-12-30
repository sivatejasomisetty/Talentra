from unittest.mock import MagicMock

import pytest
from fastapi.testclient import TestClient

from app.auth.dependencies import get_db_session
from app.main import create_app


@pytest.fixture
def client():
    app = create_app()
    db = MagicMock()
    app.dependency_overrides[get_db_session] = lambda: db
    with TestClient(app) as http:
        yield http, db


@pytest.mark.parametrize("path", ["billing", "platform/checks"])
def test_role_failure_prevents_report(client, path):
    url = "/api/v1/" + path
    with TestClient(create_app()) as http:
        assert http.get(url).status_code == 401
    http, db = client
    db.execute.return_value.scalar_one.return_value = False
    assert http.get(url).status_code == 403
    db.execute.assert_called_once()
    assert http.post(url).status_code == 405


def test_billing_scope_currency_and_time(client):
    http, db = client
    result = db.execute.return_value
    result.scalar_one.side_effect = [True, "2026-12-01"]
    result.mappings.return_value.all.side_effect = [
        [{"currency_code": "INR", "balance": "98765432109876.55"}], [], [], []
    ]
    data = http.get("/api/v1/billing").json()
    assert data["wallets"][0]["balance"] == "98765432109876.55"
    role, timestamp, wallets, events, collections, plans = [str(c.args[0]) for c in db.execute.call_args_list]
    assert "billing_admin" in role and "tenant_admin" in role and "employer_admin" not in role
    assert all("security.current_tenant_id()" in sql for sql in (wallets, events, collections, plans))
    assert "sum(e.amount)" in wallets and "sum(abs(" not in wallets
    assert "GROUP BY kind,currency_code,status" in events and events.count("UNION ALL") == 2
    assert "now()<s.period_end" in plans and "a.released_at>now()" in plans


def test_platform_diagnostics_never_open_emergency_access(client):
    http, db = client
    result = db.execute.return_value
    result.scalar_one.return_value = True
    result.mappings.return_value.one.return_value = {"as_of": "2026-12-01"}
    result.mappings.return_value.all.return_value = []
    assert http.get("/api/v1/platform/checks").status_code == 200
    role, runtime, tables = [str(c.args[0]) for c in db.execute.call_args_list]
    assert "security.is_platform_admin()" in role
    assert "open_platform_access" not in role + runtime + tables
    assert "rolbypassrls" in runtime and "platform_access_active" in runtime
    for guard in ["row_security_active", "has_any_column_privilege", "DELETE,TRUNCATE",
                  "security.audit_event", "billing.wallet_ledger_entry", "pg_has_role"]:
        assert guard in tables
