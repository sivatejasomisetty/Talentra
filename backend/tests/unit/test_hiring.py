from unittest.mock import MagicMock, patch
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.auth.dependencies import get_candidate_session, get_db_session
from app.auth.principal import Principal
from app.core.exceptions import AuthorizationError
from app.main import create_app


@pytest.fixture
def client():
    app = create_app()
    session = MagicMock()
    app.dependency_overrides[get_candidate_session] = lambda: session
    app.dependency_overrides[get_db_session] = lambda: session
    with TestClient(app) as http:
        yield http, session


def test_hiring_routes_require_identity():
    with TestClient(create_app()) as http:
        for path in ["jobs", "recruiter/jobs", "applications/me", "candidates/me", "tenants"]:
            assert http.get("/api/v1/" + path).status_code == 401


def test_external_candidate_requires_profile_and_workspace():
    user = Principal("issuer", "subject", internal_user_id=uuid4())
    workspace = uuid4()
    with patch("app.auth.dependencies.transaction_scope") as scope, patch(
        "app.auth.dependencies.set_request_context"
    ) as context:
        db = scope.return_value.__enter__.return_value
        db.execute.return_value.scalar_one.return_value = False
        for selected in (None, workspace):
            with pytest.raises(AuthorizationError):
                list(get_candidate_session(MagicMock(method="GET"), user, selected))
        context.assert_not_called()
        db.execute.return_value.scalar_one.return_value = True
        assert list(get_candidate_session(MagicMock(method="POST"), user, workspace)) == [db]
        context.assert_called_once_with(db, user.internal_user_id, workspace)
        assert "is_candidate_account" in str(db.execute.call_args.args[0])


def test_profile_field_whitelist(client):
    http, db = client
    profile = {"full_name": "Ada", "headline": "Engineer", "summary": ""}
    for forbidden in ("user_account_id", "profile_status_key", "tenant_id", "profile_completion_score"):
        assert http.patch("/api/v1/candidates/me", json={**profile, forbidden: 1}).status_code == 422
    db.execute.assert_not_called()
    db.execute.return_value.mappings.return_value.one_or_none.return_value = profile
    assert http.patch("/api/v1/candidates/me", json=profile).json() == profile
    assert "user_account_id=security.current_user_id()" in str(db.execute.call_args.args[0])


def test_submission_is_bound_to_person_and_workspace(client):
    http, db = client
    job = uuid4()
    path = f"/api/v1/jobs/{job}/applications"
    assert http.post(path, json={"candidate_profile_id": str(uuid4())}).status_code == 422
    db.execute.assert_not_called()
    result = db.execute.return_value.mappings.return_value
    result.one_or_none.return_value = {"id": str(uuid4()), "row_version": 1}
    assert http.post(path, json={"cover_note": "Hello"}).status_code == 201
    sql, params = db.execute.call_args.args
    assert params == {"job": job, "note": "Hello"}
    for guard in ("current_tenant_id()", "current_user_id()", "application_deadline",
                  "blocked_party", "is_required", "ON CONFLICT DO NOTHING"):
        assert guard in str(sql)
    result.one_or_none.return_value = None
    assert http.post(path, json={}).status_code == 409


def test_recruiter_decision_guards_and_capacity_lock(client):
    http, db = client
    path = f"/api/v1/recruiter/jobs/{uuid4()}/applications/{uuid4()}"
    for invalid in [{"stage":"withdrawn","row_version":1},{"stage":"joined","row_version":0},
                    {"stage":"joined","row_version":1,"tenant_id":str(uuid4())}]:
        assert http.patch(path,json=invalid).status_code == 422
    db.execute.assert_not_called()
    result = db.execute.return_value.mappings.return_value
    result.one_or_none.side_effect = [{"locked": None}, None]
    assert http.patch(path,json={"stage":"joined","row_version":2}).status_code == 409
    first, last = db.execute.call_args_list
    assert "pg_advisory_xact_lock" in str(first.args[0])
    sql, params = last.args
    assert params["previous"] == ["application_status.offered"]
    for guard in ("is_assigned_job_member","has_candidate_grant","is_blocked_from_candidate",
                  "current_tenant_id", "a.row_version=:version","positions_available"):
        assert guard in str(sql)


def test_withdraw_is_owned_and_versioned(client):
    http, db = client
    path = f"/api/v1/applications/{uuid4()}/withdraw"
    db.execute.return_value.mappings.return_value.one_or_none.return_value = None
    assert http.post(path,json={"row_version":3}).status_code == 409
    sql, params = db.execute.call_args.args
    assert "owns_candidate_profile" in str(sql) and params["version"] == 3


def test_queue_excludes_contact_fields(client):
    http, db = client
    db.execute.return_value.mappings.return_value.all.return_value = []
    assert http.get(f"/api/v1/recruiter/jobs/{uuid4()}/applications").json() == []
    sql = str(db.execute.call_args.args[0])
    assert "is_assigned_job_member" in sql and "is_blocked_from_candidate" in sql
    assert "email" not in sql and "phone" not in sql
    assert http.get("/api/v1/jobs?offset=-1").status_code == 422
