from datetime import datetime, timezone
from unittest.mock import MagicMock
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.auth.dependencies import get_db_session, get_candidate_session
from app.main import create_app


@pytest.fixture
def client():
    app = create_app()
    staff, student = MagicMock(), MagicMock()
    app.dependency_overrides[get_db_session] = lambda: staff
    app.dependency_overrides[get_candidate_session] = lambda: student
    with TestClient(app) as http:
        yield http, staff, student


def test_unauthenticated_campus():
    with TestClient(create_app()) as http:
        for route in ["me", "overview"]:
            assert http.get("/api/v1/campus/" + route).status_code == 401


def test_membership_alone_does_not_grant_reports(client):
    http, db, student = client
    db.execute.return_value.mappings.return_value.one_or_none.return_value = None
    assert http.get("/api/v1/campus/overview").status_code == 403
    assert db.execute.call_count == 1
    assert "placement_officer" in str(db.execute.call_args.args[0])
    student.execute.assert_not_called()


def test_placement_counts(client):
    http, db, _ = client
    result = db.execute.return_value.mappings.return_value
    result.one_or_none.return_value = {"tenant_name": "University"}
    result.one.return_value = {"applications": 2, "students": 1, "stages": {"joined": 2}, "joined_students": 1}
    result.all.return_value = []
    report = http.get("/api/v1/campus/overview").json()
    assert report["students"] == report["joined_students"] == 1
    assert report["applications"] == 2 and report["drives"] == []
    query = str(db.execute.call_args_list[1].args[0])
    for guard in ["is_blocked_from_candidate", "v.revoked_at", "g.revoked_at", "f.start_date", "f.end_date",
                  "a.tenant_id<>v.tenant_id", "count(DISTINCT candidate_profile_id)"]:
        assert guard in query


def test_student_permissions_require_migration(client):
    http, staff, student = client
    staff.execute.return_value.scalar_one.return_value = False
    assert http.get("/api/v1/campus/me").status_code == 503
    staff.execute.return_value.scalar_one.return_value = True
    staff.execute.return_value.mappings.return_value.all.return_value = []
    assert http.get("/api/v1/campus/me").json() == []
    student.execute.assert_not_called()


def test_share_and_revoke_use_version_and_candidate_scope(client):
    http, staff, student = client
    stamp = datetime.now(timezone.utc)
    student.execute.return_value.scalar_one.side_effect = [True, stamp, True, None, True, 0]
    share = "/api/v1/campus/share/" + str(uuid4())
    consent = {"grant_id": None, "granted_at": None}
    for invalid in [{"days": 365}, {"days": 7, "tenant_id": str(uuid4())}]:
        assert http.post(share, json={**consent, **invalid}).status_code == 422
    student.execute.assert_not_called()
    assert http.post(share, json={**consent, "days": 7}).status_code == 200
    revoke = "/api/v1/campus/revoke/" + str(uuid4())
    body = {"granted_at": stamp.isoformat()}
    assert http.post(revoke, json=body).status_code == 409
    assert http.post(revoke, json=body).json() == {"applications_revoked": 0}
    assert student.execute.call_args.args[1]["granted_at"] == stamp
    staff.execute.assert_not_called()
