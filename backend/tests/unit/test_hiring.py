import json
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


def test_screening_publication_checks_whole_form_and_rejects_partial_writes(client):
    http, db = client
    path = "/api/v1/employer/jobs"
    payload = dict(posting_id=str(uuid4()), membership_id=str(uuid4()), title="Engineer",
                   description="Maintain storage systems", city="Bengaluru", days=30, positions=1,
                   category="permanent", employment="permanent", arrangement="hybrid")
    choice = dict(type="single_choice", prompt="Shift", required=True, options=["Day", "Night"])
    for invalid in [[choice, {**choice, "prompt": " shift "}], [{**choice, "type": "boolean"}],
                    [{**choice, "required": "false"}], [{**choice, "prompt": "  "}],
                    [{**choice, "options": ["Day", " day"]}], [{**choice, "options": ["Day"]}],
                    [{**choice, "options": ["a", "b" * 501]}], [{**choice, "id": str(uuid4())}],
                    [{**choice, "prompt": str(i)} for i in range(21)]]:
        assert http.post(path, json={**payload, "questions": invalid}).status_code == 422
    db.execute.assert_not_called()
    valid = {**payload, "questions": [choice, dict(prompt="Experience", type="text", required=False)]}
    db.execute.return_value.scalar_one.side_effect = [False, True, None, True, 2]
    assert http.post(path, json=valid).status_code == 503
    assert db.execute.call_count == 1
    job = {"id": payload["posting_id"]}
    db.execute.return_value.mappings.return_value.one_or_none.side_effect = [job, job, job, job]
    assert http.post(path, json=valid).status_code == 409
    assert db.execute.call_count == 5
    call = db.execute.call_args
    assert "attach_screening_form" in str(call.args[0])
    assert json.loads(call.args[1]["questions"])[0] == choice
    assert call.args[1]["job"] == job["id"]
    response = http.post(path, json=valid)
    assert response.status_code == 201 and response.json()["question_count"] == 2


def test_review_checks_assignment_consent_version_and_audits_without_content(client):
    http, db = client
    job, application = str(uuid4()), str(uuid4())
    path = f"/api/v1/recruiter/jobs/{job}/applications/{application}/review"
    assert http.post(path, json={"row_version": 0}).status_code == 422
    db.execute.assert_not_called()
    result = {"id": application, "row_version": 2, "cover_note": "private note",
              "answers": [{"prompt": "Experience", "value": "private answer", "options": []}]}
    db.execute.return_value.mappings.return_value.one_or_none.side_effect = [None, result]
    assert http.post(path, json={"row_version": 1}).status_code == 409
    assert db.execute.call_count == 1
    response = http.post(path, json={"row_version": 2})
    assert response.json() == result
    assert response.headers["cache-control"] == "no-store"
    sql = str(db.execute.call_args_list[1].args[0])
    for check in ("is_assigned_job_member", "has_candidate_grant", "is_blocked_from_candidate",
                  "f.job_requirement_id=j.id", "a.row_version=:version", "application_status.withdrawn",
                  "security.current_tenant_id()", "p.user_account_id<>security.current_user_id()"):
        assert check in sql
    assert db.execute.call_args.args[1]["action"] == "application.screening.reviewed"
    assert "private" not in str(db.execute.call_args.args[1])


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
    result.one_or_none.return_value = {"id": str(uuid4()), "row_version": 1, "forms": []}
    assert http.post(path, json={"cover_note": "Hello"}).status_code == 201
    sql, params = db.execute.call_args_list[-2].args
    assert "INSERT INTO security.audit_event" in str(db.execute.call_args.args[0])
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


def test_publication_is_atomic_and_scoped(client):
    http, db = client
    payload = dict(posting_id=str(uuid4()), membership_id=str(uuid4()), title="Engineer",
                   description="Build resilient systems.", city="Bengaluru", days=30, positions=1,
                   category="permanent", employment="permanent", arrangement="hybrid")
    path = "/api/v1/employer/jobs"
    assert http.post(path, json={**payload,"positions":0}).status_code == 422
    assert http.post(path, json={**payload,"tenant_id":str(uuid4())}).status_code == 422
    db.execute.assert_not_called()
    job = {"id":payload["posting_id"], "public_id":"JOB-test"}
    result = db.execute.return_value.mappings.return_value
    result.one_or_none.side_effect = [job,None]
    assert http.post(path,json=payload).status_code == 409
    assert db.execute.call_count == 2
    db.reset_mock()
    result.one_or_none.side_effect = [job,{"id":str(uuid4())}]
    assert http.post(path,json=payload).status_code == 201
    create, assign, publish_log, assign_log = db.execute.call_args_list
    for call in (create, assign):
        sql = str(call.args[0])
        for check in ("tenant_admin","verification_status.verified","organisation_role.recruiter",
                      "is_tenant_member","membership_status.active","current_tenant_id"):
            assert check in sql
    assert "ON CONFLICT DO NOTHING" in str(create.args[0])
    assert publish_log.args[1]["action"] == "job.published"
    assert assign_log.args[1]["action"] == "job.recruiter_assigned"

    db.reset_mock()
    invite = {**payload, "consultant_membership_id": str(uuid4())}
    result.one_or_none.side_effect = [job, {"id": uuid4()}, {"id": uuid4()}, None]
    assert http.post(path, json=invite).status_code == 409
    assert db.execute.call_count == 4
    sql = str(db.execute.call_args.args[0])
    for guard in ["sourcing.consultant_engagement", "c.id=:consultant_membership_id",
                  "is_tenant_member", "'consultant'", "current_tenant_id()"]:
        assert guard in sql
    result.one_or_none.side_effect = [job, {"id": uuid4()}, {"id": uuid4()}, {"id": uuid4()}]
    assert http.post(path, json=invite).json()["invited"] is True


def test_job_questions_are_validated_in_the_submission_transaction(client):
    http, db = client
    path = f"/api/v1/jobs/{uuid4()}/applications"
    ids = [str(uuid4()) for _ in range(4)]
    a, b, c = (str(uuid4()) for _ in range(3))
    form = {"required": True, "questions": [
        {"id": ids[0], "type": "text", "required": True, "options": []},
        {"id": ids[1], "type": "boolean", "required": True, "options": []},
        {"id": ids[2], "type": "single_choice", "required": True, "options": [{"id": a}]},
        {"id": ids[3], "type": "multiple_choice", "required": True, "options": [{"id": b}, {"id": c}]},
    ]}
    db.execute.return_value.mappings.return_value.one_or_none.return_value = {
        "id": str(uuid4()), "forms": [form], "row_version": 1
    }
    answers = [{"question_id": ids[0], "value": "Data engineering"},
               {"question_id": ids[1], "value": "false"},
               {"question_id": ids[2], "options": [a]},
               {"question_id": ids[3], "options": [b, c]}]
    for invalid in [[], answers[:3], answers + answers[:1],
                    answers + [{"question_id": str(uuid4()), "value": "another job"}],
                    [{**answers[0], "value": " "}, *answers[1:]],
                    [answers[0], {**answers[1], "value": "sometimes"}, *answers[2:]],
                    [*answers[:2], {**answers[2], "options": [b]}, answers[3]],
                    [*answers[:3], {**answers[3], "options": [c, c]}]]:
        db.reset_mock()
        assert http.post(path, json={"answers": invalid}).status_code == 422
        assert db.execute.call_count == 1
        assert "f.job_requirement_id=application.job_requirement_id" in str(db.execute.call_args.args[0])

    db.reset_mock()
    db.execute.return_value.all.side_effect = [[1, 2, 3, 4], [1, 2, 3]]
    response = http.post(path, json={"answers": answers})
    assert response.status_code == 201 and "forms" not in response.json()
    queries = [str(c.args[0]) for c in db.execute.call_args_list]
    assert len(queries) == 4
    assert "application_answer(" in queries[1] and "application_answer_option(" in queries[2]
    assert "audit_event" in queries[3]
    db.execute.return_value.all.side_effect = [[1, 2, 3, 4], [1, 2]]
    assert http.post(path, json={"answers": answers}).status_code == 409


def test_pipeline_filters_only_after_visibility_and_reports_one_snapshot(client):
    http, db = client
    job = uuid4()
    path = f"/api/v1/recruiter/jobs/{job}/pipeline"
    with TestClient(create_app()) as anonymous:
        assert anonymous.get(path).status_code == 401
    for query in ["?focus=other", "?offset=-1"]:
        assert http.get(path+query).status_code == 422
    db.execute.assert_not_called()
    result = db.execute.return_value.mappings.return_value
    result.one_or_none.return_value = None
    assert http.get(path).status_code == 404
    result.one_or_none.return_value = dict(total=28, counts={"applied": 28}, aged=27, items=[])
    db.execute.reset_mock()
    response = http.get(path+"?focus=aged&offset=25")
    assert response.json()["aged"] == 27
    db.execute.assert_called_once()
    query, params = db.execute.call_args.args
    assert params == {"job":job, "offset":25,"focus":"aged"}
    sql = str(query)
    before, after = sql.split("), summary AS")
    for guard in ["j.id=:job", "current_tenant_id", "is_assigned_job_member", "organisation_membership",
                  "has_candidate_grant","is_blocked_from_candidate","can_access_candidate_profile",
                  "p.deleted_at IS NULL"]:
        assert guard in before
    assert "LIMIT" not in before and "LIMIT 25 OFFSET" in after
    assert "168 hours" in after and "statement_timestamp()" in after
    assert all(field not in sql for field in ["email", "phone", "cover_note", "answer_text"])


def test_phone_is_personal_and_masked(client):
    http, db = client
    path = "/api/v1/candidates/me/phone"
    with TestClient(create_app()) as guest:
        assert guest.get(path).status_code == 401
        assert guest.post(path, json={"action": "remove"}).status_code == 401
    db.execute.return_value.scalar_one.return_value = False
    assert http.get(path).json() == {"available": False}
    sample = {"action": "save", "number": "+919999000456", "country": "IN"}
    assert http.post(path, json=sample).status_code == 503
    db.execute.return_value.scalar_one.return_value = True
    data = {"available": True, "phone": {"ending": "0456", "row_version": 1,
            "contact_id": str(uuid4()), "private": True, "verified": False},
            "countries": [{"code": "IN", "name": "India"}]}
    db.execute.return_value.mappings.return_value.one_or_none.return_value = data
    response = http.get(path)
    assert response.json() == data and response.headers["cache-control"] == "no-store"
    sql = str(db.execute.call_args.args[0])
    assert "right(c.contact_value,4)" in sql and "p.user_account_id=security.current_user_id()" in sql
    assert "current_tenant_id" not in sql and "c.is_primary" in sql


def test_phone_validation_and_stale_edits(client):
    http, db = client
    path = "/api/v1/candidates/me/phone"
    sample = {"action":"save","number":"+919999000456","country":"IN"}
    for bad in [{"number":"+14155550100"}, {"number":"+91 00000000"}, {"number":"+9100"},
                {"number":"+9112345678901234"}, {"country":"91"}, {"country":"in"}, {"country":None},
                {"contact_id":str(uuid4())}, {"row_version":1}, {"is_verified": True},
                {"visibility_key":"visibility.granted"}, {"actor":str(uuid4())}, {"action":"remove"}]:
        response = http.post(path, json={**sample,**bad})
        assert response.status_code == 422 and "number" not in response.text
        assert (bad.get("number") or sample["number"]) not in response.text
    db.execute.assert_not_called()
    db.execute.return_value.scalar_one.side_effect=[True,"added",True,"updated",True,None,True,"removed"]
    assert http.post(path,json=sample).json()=={"status":"added"}
    version = {"contact_id":str(uuid4()),"row_version":1}
    changed = {**sample,**version,"country":"US","number":"+14155550100"}
    assert http.post(path,json=changed).json()=={"status":"updated"}
    assert http.post(path,json=changed).status_code==409
    assert http.post(path,json={**version,"row_version":2,"action":"remove"}).json()=={"status":"removed"}
    query, params = db.execute.call_args.args
    assert "profile.edit_private_phone" in str(query)
    assert params["country"] is None and params["number"] is None and params["row_version"]==2
