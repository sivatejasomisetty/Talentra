from unittest.mock import MagicMock
from uuid import uuid4

from fastapi.testclient import TestClient

from app.auth.dependencies import get_db_session
from app.main import create_app


def test_discovery_requires_authentication():
    with TestClient(create_app()) as client:
        assert client.get("/api/v1/me/workspaces?role=recruiter").status_code == 401


def test_directory_projection_role_validation_and_legacy():
    app = create_app()
    db = MagicMock()
    app.dependency_overrides[get_db_session] = lambda: db
    url = "/api/v1/me/workspaces"
    with TestClient(app) as client:
        for role in ("candidate", "student", "gig_worker", "platform_admin", "", "unknown"):
            assert client.get(url, params={"role": role}).status_code == 422
        db.execute.assert_not_called()
        db.execute.return_value.scalar_one.return_value = False
        old = client.get(url, params={"role": "recruiter"})
        assert old.json() == {"available": False, "workspaces": []}
        assert "to_regprocedure" in str(db.execute.call_args.args[0])
        db.execute.return_value.scalar_one.return_value = True
        uid = str(uuid4())
        public = dict(id=uid, tenant_name="Nila Analytics")
        db.execute.return_value.mappings.return_value.all.return_value = [{**public, "private": "ignore"}]
        for role in ("tenant_admin", "employer_admin", "placement_officer", "recruiter", "consultant", "billing_admin"):
            reply = client.get(url, params={"role": role, "user_id": str(uuid4())})
            assert reply.status_code == 200
            assert reply.headers["cache-control"] == "no-store"
            assert reply.json() == {"available": True, "workspaces": [public]}
            stmt, params = db.execute.call_args.args
            assert "security.my_workspaces(:role)" in str(stmt) and params == {"role": role}
        db.execute.return_value.mappings.return_value.all.return_value = []
        assert client.get(url, params={"role":"recruiter"}).json() == {"available":True, "workspaces":[]}
