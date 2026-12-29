from uuid import UUID

from fastapi.testclient import TestClient

from app.auth.dependencies import get_current_principal, get_db_session
from app.auth.principal import Principal
from app.main import create_app


class FakeResult:
    def __init__(self, value):
        self.value = value

    def scalar_one(self):
        return self.value

    def mappings(self):
        return self

    def one(self):
        return self.value


class FakeSession:
    def __init__(self, analytics_role="employer_admin", median_days=12.5):
        self.analytics_role = analytics_role
        self.median_days = median_days
        self.statements = []

    def execute(self, statement, _params=None):
        from app.api.v1.analytics import AFFILIATIONS, OVERVIEW, REPORT_ACCESS

        self.statements.append(statement)
        if statement is REPORT_ACCESS:
            return FakeResult(self.analytics_role if _params["role"] in (None, self.analytics_role) else None)
        if statement is AFFILIATIONS:
            assert self.analytics_role != "recruiter"
            return FakeResult(dict(registered_candidates=8,
                                   registrations_by_month=[{"label": "Jan 2026", "value": 2}]))
        assert statement is OVERVIEW
        assert _params["assigned_only"] is (self.analytics_role == "recruiter")
        sql = str(statement)
        assert sql.count("FROM recruitment.application a") == 1
        assert sql.count("FROM recruitment.job_requirement j") == 1
        assert sql.count("JOIN recruitment.application_status_event e") == 1
        assert "profile.candidate_tenant_affiliation" not in sql
        assert "a.submitted_at <= now()" in sql
        assert "e.changed_at BETWEEN a.submitted_at AND now()" in sql
        assert "security.is_assigned_job_member(j.id, j.tenant_id)" in sql
        assert "(j.id, j.tenant_id) = (a.job_requirement_id, a.tenant_id)" in sql
        return FakeResult({
            "snapshot_at": "2026-12-22T10:00:00Z", "total_jobs": 2, "published_jobs": 1,
            "open_job_age": dict(
                scheduled=0, missing_date=0, expired=0, at_capacity=0, over_capacity=0,
                bands=[dict(start_day=day, jobs=int(day == 30), without_applications=0)
                       for day in (0, 7, 30, 60, 90)],
            ),
            "applications": 4, "unique_applicants": 3, "unique_joined_applicants": 1,
            "joined": 1, "applications_last_30_days": 2, "median_days_to_join": self.median_days,
            "missing_history": 0,
            "applications_by_status": [dict(label="applied", value=3), dict(label="joined", value=1)],
            "applications_by_month": [dict(label="Jan 2026", value=4)],
            "applications_by_source": [dict(label="Direct", value=4, joined=1, aged_applied=2,
                                            recent=2, recent_joined=0, recent_aged_applied=1)],
            "jobs_by_status": [dict(label="published", value=1), dict(label="draft", value=1)],
            "jobs_by_employment_type": [dict(label="Full Time", value=1)],
            "jobs_by_city": [dict(label="Bengaluru", value=1)],
            "category_months": [dict(month="2026-01", label="Software", value=4, joined=1)],
            "jobs_by_category": [dict(label="Campus Fresher", value=1)],
            "top_jobs_by_applications": [dict(reference="ROLE-01", positions=2, title="Data Analyst",
                                             city="Bengaluru", status="published", applications=4, joined=1)],
            "top_skills_in_demand": [dict(label="Python", value=1)],
        })


def _client(session: FakeSession) -> TestClient:
    app = create_app()
    app.dependency_overrides[get_db_session] = lambda: session
    app.dependency_overrides[get_current_principal] = lambda: Principal(
        issuer="https://issuer.example",
        subject="candidate-123",
    )
    return TestClient(app)


def test_analytics_overview_returns_workspace_aggregates_only():
    tenant_id = UUID("00000000-0000-4000-8000-000000000102")
    session = FakeSession()
    with _client(session) as client:
        response = client.get(
            "/api/v1/analytics/overview",
            headers={"X-Tenant-Id": str(tenant_id)},
        )

    assert response.status_code == 200
    assert len(session.statements) == 3
    body = response.json()
    assert body["scope"] == "tenant"
    assert body["tenant_id"] == str(tenant_id)
    assert body["metrics"]["registered_candidates"] == 8
    assert body["metrics"]["total_jobs"] == 2
    assert body["metrics"]["published_jobs"] == 1
    assert body["open_job_age"]["bands"][2] == dict(start_day=30, jobs=1, without_applications=0)
    assert body["metrics"]["applications"] == 4
    assert body["metrics"]["applications_last_30_days"] == 2
    assert body["metrics"]["unique_applicants"] == 3
    assert body["metrics"]["applications_per_job"] == 2.0
    assert body["metrics"]["median_days_to_join"] == 12.5
    assert body["category_months"] == [{"month": "2026-01", "label": "Software", "value": 4, "joined": 1}]
    assert body["metrics"]["joined"] == 1
    assert body["metrics"]["unique_joined_applicants"] == 1
    assert body["applications_by_status"] == [
        {"label": "applied", "value": 3},
        {"label": "joined", "value": 1},
    ]
    assert body["applications_by_month"] == [{"label": "Jan 2026", "value": 4}]
    assert body["registrations_by_month"] == [{"label": "Jan 2026", "value": 2}]
    assert body["jobs_by_employment_type"] == [{"label": "Full Time", "value": 1}]
    assert body["jobs_by_status"] == [
        {"label": "published", "value": 1},
        {"label": "draft", "value": 1},
    ]
    assert body["jobs_by_city"] == [{"label": "Bengaluru", "value": 1}]
    assert body["jobs_by_category"] == [{"label": "Campus Fresher", "value": 1}]
    assert body["applications_by_source"] == [{"label": "Direct", "value": 4, "joined": 1, "aged_applied": 2,
                     "recent": 2, "recent_joined": 0, "recent_aged_applied": 1}]
    assert body["top_skills_in_demand"] == [{"label": "Python", "value": 1}]
    assert body["top_jobs_by_applications"] == [{
        "reference": "ROLE-01",
        "positions": 2,
        "title": "Data Analyst",
        "city": "Bengaluru",
        "status": "published",
        "applications": 4,
        "joined": 1,
    }]
    assert body["data_quality"]["applications_missing_status_history"] == 0
    assert body["snapshot_at"]
    assert "candidate_profile" not in body


def test_analytics_overview_denies_non_analytics_workspace_roles():
    with _client(FakeSession(analytics_role=None)) as client:
        response = client.get(
            "/api/v1/analytics/overview",
            headers={"X-Tenant-Id": "00000000-0000-4000-8000-000000000102"},
        )

    assert response.status_code == 403


def test_hiring_reports_cannot_fall_back_to_a_different_grant():
    headers = {"X-Tenant-Id": "00000000-0000-4000-8000-000000000102"}
    session = FakeSession(analytics_role="recruiter")
    with _client(session) as client:
        url = "/api/v1/analytics/overview"
        report = client.get(url, params={"role": "recruiter"}, headers=headers).json()
        assert len(session.statements) == 2
        assert report["report_role"] == "recruiter"
        assert report["metrics"]["registered_candidates"] is None
        assert report["registrations_by_month"] == []
        for route in (url, "/api/v1/analytics/progression"):
            session.analytics_role = "recruiter"
            assert client.get(route, params={"role": "tenant_admin"}, headers=headers).status_code == 403
            session.analytics_role = "tenant_admin"
            assert client.get(route, params={"role": "recruiter"}, headers=headers).status_code == 403
            for role in ("placement_officer", "platform_admin", "unknown"):
                assert client.get(route, params={"role": role}, headers=headers).status_code == 422


def test_analytics_overview_allows_missing_join_timing_data():
    with _client(FakeSession(median_days=None)) as client:
        response = client.get(
            "/api/v1/analytics/overview",
            headers={"X-Tenant-Id": "00000000-0000-4000-8000-000000000102"},
        )

    assert response.status_code == 200
    assert response.json()["metrics"]["median_days_to_join"] is None


def test_empty_hiring_response_normalizes_empty_aggregates_without_inventing_join_times():
    from app.api.v1.analytics import OVERVIEW, AFFILIATIONS

    class EmptyWorkspace(FakeSession):
        def execute(self, statement, _params=None):
            result = super().execute(statement, _params)
            if statement is AFFILIATIONS:
                return FakeResult(dict(registered_candidates=0, registrations_by_month=None))
            if statement is OVERVIEW:
                for key, value in result.value.items():
                    if isinstance(value, list):
                        result.value[key] = None  # json_agg on an empty relation
                    if isinstance(value, int):
                        result.value[key] = 0
                for band in result.value["open_job_age"]["bands"]:
                    band["jobs"] = 0
            return result

    for role in ("recruiter", "tenant_admin", "employer_admin"):
        with _client(EmptyWorkspace(analytics_role=role, median_days=None)) as client:
            response = client.get(
                "/api/v1/analytics/overview", params={"role": role},
                headers={"X-Tenant-Id": "00000000-0000-4000-8000-000000000102"},
            )
        assert response.status_code == 200
        body = response.json()
        assert body["metrics"]["applications_per_job"] == 0
        assert body["metrics"]["registered_candidates"] == (None if role == "recruiter" else 0)
        assert body["metrics"]["median_days_to_join"] is None
        assert body["data_quality"]["applications_missing_status_history"] == 0
        assert body["top_jobs_by_applications"] == body["registrations_by_month"] == []
        assert body["category_months"] == body["applications_by_month"] == []


def test_analytics_dashboard_is_served_without_snapshot_upload():
    with TestClient(create_app()) as client:
        response = client.get("/analytics")

    assert response.status_code == 200
    assert "cache-control" in response.headers
    assert "/api/v1/analytics/overview" in response.text
    assert "snapshot-file" not in response.text


def test_progression_scope_and_cutoff():
    from unittest.mock import MagicMock
    from app.api.v1.analytics import STAGES

    session = MagicMock()
    headers = {"X-Tenant-Id": "00000000-0000-4000-8000-000000000102"}
    path = "/api/v1/analytics/progression"
    with _client(session) as client:
        assert client.get(path).status_code == 403
        for window in ["0", "366", "year"]:
            assert client.get(path + "?days=" + window, headers=headers).status_code == 422
        session.execute.assert_not_called()
        session.execute.return_value.scalar_one.return_value = None
        assert client.get(path, headers=headers).status_code == 403
        session.execute.assert_called_once()
        session.execute.return_value.scalar_one.return_value = "recruiter"
        record = dict(as_of="2026-04-01", since="2026-01-01", submitted=0, missing=0,
                      changed=0, waiting=0, overdue=0, median_hours=None, oldest_hours=None,
                      posted_jobs=2, post_applications=0, jobs_with_applications=0,
                      speed=dict(joined_jobs=0, median_application_hours=None, median_join_hours=None,
                                 milestones=[dict(day=d, eligible=2, applied=0, joined=0)
                                             for d in [7, 14, 30, 60]]),
                      screen_to_shortlist=0, shortlist_to_interview=0, interview_to_offer=0, offer_to_join=0)
        for stage in STAGES:
            record["current_" + stage] = record["reached_" + stage] = 0
        session.execute.return_value.mappings.return_value.one.return_value = record
        response = client.get(path, headers=headers)
        assert response.status_code == 200
        assert response.json()["report_role"] == "recruiter"
        assert len(response.json()["stages"]) == len(STAGES)
        assert response.json()["speed"] == record["speed"]
        assert response.json()["response"] == dict(changed=0, waiting=0, overdue=0,
                                                   median_hours=None, oldest_hours=None)
        assert response.json()["postings"] == dict(posted_jobs=2, post_applications=0,
                                                   jobs_with_applications=0)
        sql, params = session.execute.call_args.args
        assert params["assigned_only"] is True and params["days"] == 90
        for guard in ["security.is_assigned_job_member", "a.tenant_id=:tenant_id", "previous_status_key <> stage",
                      "ORDER BY e.changed_at,e.id", "e.changed_at BETWEEN a.submitted_at AND now()",
                      "offered < last_joined"]:
            assert guard in str(sql)
