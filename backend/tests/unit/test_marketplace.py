from unittest.mock import MagicMock, patch
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.exc import DBAPIError

from app.auth.dependencies import get_db_session, get_worker_session
from app.auth.principal import Principal
from app.core.exceptions import AuthorizationError
from app.main import create_app


@pytest.fixture
def client():
    app = create_app()
    db = MagicMock()
    app.dependency_overrides[get_worker_session] = lambda: db
    app.dependency_overrides[get_db_session] = lambda: db
    with TestClient(app) as http:
        yield http, db


def test_marketplace_requires_identity():
    with TestClient(create_app()) as http:
        for path in ["gigs", "gigs/mine", "gigs/earnings", "employer/gigs", "consulting",
                     "gigs/outcomes", "employer/gigs/outcomes"]:
            assert http.get("/api/v1/" + path).status_code == 401


def test_gig_outcomes_require_scoped_identity_and_valid_window(client):
    http, db = client
    worker = "/api/v1/gigs/outcomes"
    employer = "/api/v1/employer/gigs/outcomes"
    for days in [0, 366]:
        assert http.get(worker, params={"days": days}).status_code == 422
    db.execute.return_value.scalar_one.return_value = False
    assert http.get(employer).status_code == 403
    db.execute.return_value.mappings.return_value.all.return_value = [{"applications": 3}]
    assert http.get(worker + "?days=10").json() == [{"applications": 3}]
    query, params = db.execute.call_args.args
    assert "security.current_user_id()" in str(query) and params == {"days": 10}
    assert "fill_times" not in str(query)
    db.execute.return_value.scalar_one.return_value = True
    assert http.get(employer).status_code == 200
    query, params = db.execute.call_args.args
    assert "a.tenant_id=security.current_tenant_id()" in str(query) and params == {"days": 90}
    assert "fill_times" in str(query) and "r.tenant_id=security.current_tenant_id()" in str(query)


def test_worker_scope_is_not_staff_scope():
    actor = Principal("issuer", "subject", internal_user_id=uuid4())
    workspace = uuid4()
    request = MagicMock(method="GET")
    with patch("app.auth.dependencies.transaction_scope") as scope, patch(
        "app.auth.dependencies.set_request_context"
    ) as context:
        db = scope.return_value.__enter__.return_value
        db.execute.return_value.scalar_one.return_value = False
        for selected in (None, workspace):
            with pytest.raises(AuthorizationError):
                list(get_worker_session(request, actor, selected))
        context.assert_not_called()
        db.execute.return_value.scalar_one.return_value = True
        assert list(get_worker_session(request, actor, workspace)) == [db]
        assert "is_gig_worker_account" in str(db.execute.call_args.args[0])
        context.assert_called_once_with(db, actor.internal_user_id, workspace)
        db.execute.return_value.scalar_one.return_value = False
        with pytest.raises(AuthorizationError):
            list(get_db_session(request, actor, workspace))
        assert "is_tenant_member" in str(db.execute.call_args.args[0])


def test_posting_parameters_and_idempotency(client):
    http, db = client
    path = "/api/v1/employer/gigs"
    post = dict(posting_id=str(uuid4()), organisation_id=str(uuid4()), title="Design",
                description="Prepare reports", category="design", capacity=1, basis="daily",
                amount="125.40", currency="INR", start_at="2034-01-01T10:30:00+05:30",
                end_at="2034-01-01T07:00:00Z")
    for invalid in [dict(capacity=0), dict(start_at="2034-01-01T10:00:00"), dict(accepted_count=1),
                    dict(end_at="2034-01-01T05:00:00Z"), dict(amount="1.001"), dict(currency="XXX")]:
        assert http.post(path, json={**post, **invalid}).status_code == 422
    db.execute.assert_not_called()
    result = db.execute.return_value.mappings.return_value
    result.one_or_none.return_value = {"id": str(uuid4())}
    assert http.post(path, json=post).status_code == 201
    query, params = db.execute.call_args_list[-2].args
    for guard in ["verification_status.verified", "has_tenant_role", "ON CONFLICT", ":start_at>now()"]:
        assert guard in str(query)
    assert params["reference"] == "GIG-" + post["posting_id"].replace("-", "")
    result.one_or_none.return_value = None
    assert http.post(path, json=post).status_code == 409
    db.execute.return_value.scalar_one.return_value = False
    assert http.get(path).status_code == 403


def test_application_and_fulfilment_scope(client):
    http, db = client
    path = f"/api/v1/gigs/{uuid4()}/applications"
    assert http.post(path, json={"gig_worker_profile_id": str(uuid4())}).status_code == 422
    result = db.execute.return_value.mappings.return_value
    result.one_or_none.return_value = {"id": str(uuid4())}
    assert http.post(path, json={}).status_code == 201
    sql = str(db.execute.call_args_list[-2].args[0])
    for guard in ["current_user_id()", "current_tenant_id()", "r.start_at>now()", "accepted_count",
                  "tstzrange", "'[)'", "ON CONFLICT DO NOTHING"]:
        assert guard in sql
    assert "audit_event" in str(db.execute.call_args.args[0])
    result.one_or_none.return_value = None
    assert http.post(path, json={}).status_code == 409
    result.all.return_value = []
    assert http.get("/api/v1/gigs/mine").json() == []
    sql = str(db.execute.call_args.args[0])
    assert "w.user_account_id=security.current_user_id()" in sql and "raw_payload" not in sql
    assert "LEFT JOIN gig.gig_request" in sql


def test_accept_race_is_a_conflict(client):
    http, db = client
    path = f"/api/v1/employer/gigs/{uuid4()}/applications/{uuid4()}/accept"
    db.execute.return_value.mappings.return_value.one_or_none.return_value = None
    assert http.post(path).status_code == 409
    sql = str(db.execute.call_args.args[0])
    for guard in ["gig.accept_gig_application", "r.id=:gig", "a.id=:id", "blacklist",
                  "has_tenant_role", "w.user_account_id<>security.current_user_id()"]:
        assert guard in sql
    exc = Exception("private database detail")
    exc.sqlstate = "23P01"
    db.execute.side_effect = DBAPIError(None, {}, exc)
    response = http.post(path)
    assert response.status_code == 409 and "private database detail" not in response.text


def test_consultant_decision_is_personal_and_single_use(client):
    http, db = client
    path = f"/api/v1/consulting/{uuid4()}/respond"
    for invalid in [{"accept": "false"}, {"accept": True, "consultant_user_id": str(uuid4())}]:
        assert http.post(path, json=invalid).status_code == 422
    db.execute.assert_not_called()
    result = db.execute.return_value.mappings.return_value
    result.one_or_none.return_value = {"id": str(uuid4())}
    assert http.post(path, json={"accept": True}).status_code == 200
    assert "j.application_deadline" in str(db.execute.call_args.args[0])
    sql = str(db.execute.call_args_list[-2].args[0])
    for guard in ["sourcing.respond_to_engagement", "consultant_user_id=security.current_user_id()",
                  "e.tenant_id=security.current_tenant_id()", "engagement_status.invited", "s.due_at>now()"]:
        assert guard in sql
    result.one_or_none.return_value = None
    assert http.post(path, json={"accept": False}).status_code == 409


def test_decision_requires_scoped_identity_and_migration(client):
    http, db = client
    application, gig = uuid4(), uuid4()
    with TestClient(create_app()) as anonymous:
        for action, status in [("withdraw", "withdrawn"), ("cancel", "cancellation_pending"),
                               ("reject", "rejected")]:
            staff = action == "reject"
            prefix = f"employer/gigs/{gig}" if staff else "gigs"
            path = f"/api/v1/{prefix}/applications/{application}/{action}"
            assert anonymous.post(path, json={}).status_code == 401
            assert http.post(path, json={"actor": str(uuid4())}).status_code == 422
            db.execute.return_value.scalar_one.side_effect = [False, True, None, True, status]
            assert http.post(path).status_code == 503
            assert http.post(path).status_code == 409
            assert http.post(path, json={}).json() == {"status": status}
            query, params = db.execute.call_args.args
            assert "gig.decide_application" in str(query)
            assert params == dict(application=application, action=action, request=gig if staff else None)


def test_provider_coverage_and_capacity_are_workspace_scoped(client):
    http, db = client
    result = db.execute.return_value.mappings.return_value
    figures = dict(currency_code="INR", snapshots=2, total="0.00", total_count=1,
                   projected=None, projected_count=0, estimated="12345678901234567.89", estimated_count=2)
    result.all.return_value = [figures]
    assert http.get("/api/v1/gigs/earnings").json() == [figures]
    query = str(db.execute.call_args.args[0])
    for guard in ["current_tenant_id()", "current_user_id()", "GROUP BY f.currency_code",
                  "count(f.projected_earnings)", "sum(f.total_earnings)::text", "last_reconciled_at IS NOT NULL"]:
        assert guard in query
    assert "LIMIT" not in query and "price_amount" not in query
    db.execute.return_value.scalar_one.return_value = True
    result.all.return_value = []
    result.one_or_none.return_value = dict(shifts=3, places=11, reserved=7)
    assert http.get("/api/v1/employer/gigs?offset=20").json()["capacity"]["reserved"] == 7
    query = str(db.execute.call_args_list[-3].args[0])
    assert "sum(accepted_count)" in query and "start_at>now()" in query and "LIMIT" not in query
    assert http.get("/api/v1/gigs/mine").json() == []
    assert "gig.worker_shift" in str(db.execute.call_args.args[0])


def test_filled_gig_allows_rejection_but_cannot_reserve(client):
    http, db = client
    path = f"/api/v1/employer/gigs/{uuid4()}/applications"
    db.execute.return_value.scalar_one.return_value = True
    db.execute.return_value.mappings.return_value.all.return_value = []
    assert http.get(path).json() == []
    sql, params = db.execute.call_args.args
    assert params["decision"] is True
    assert "gig_request_status.filled" in str(sql) and "AS can_accept" in str(sql)
    db.execute.return_value.mappings.return_value.one_or_none.return_value = None
    assert http.post(path + f"/{uuid4()}/accept").status_code == 409
    sql = str(db.execute.call_args.args[0])
    assert "gig_request_status.filled" not in sql and "r.accepted_count<r.capacity" in sql
