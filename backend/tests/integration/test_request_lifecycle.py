"""Exercise real signature verification and API dependencies with an isolated session double."""
import json
from http.server import BaseHTTPRequestHandler, HTTPServer
from threading import Thread
from time import time
from unittest.mock import MagicMock, patch
from uuid import uuid4

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError

from app.core.config import Settings
from app.db.session import RUNTIME_CHECK
from app.main import create_app


@pytest.fixture
def boundary():
    signing = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    jwk = jwt.algorithms.RSAAlgorithm.to_jwk(signing.public_key(), as_dict=True)
    document = json.dumps({"keys": [dict(jwk, kid="local", use="sig", alg="RS256")]}).encode()
    key_requests = []

    class Keys(BaseHTTPRequestHandler):
        def do_GET(self):
            key_requests.append(self.path)
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(document)))
            self.end_headers()
            self.wfile.write(document)

        def log_message(self, *args):
            pass

    server = HTTPServer(("127.0.0.1", 0), Keys)
    thread = Thread(target=server.serve_forever, kwargs={"poll_interval": 0.05}, daemon=True)
    thread.start()
    try:
        issuer = "https://session.test"
        settings = Settings(_env_file=None, app_env="development", database_url="", oidc_issuer=issuer, oidc_audience="api",
                            oidc_algorithms="RS256", oidc_browser_client_id="test",
                            oidc_jwks_url=f"http://127.0.0.1:{server.server_port}/keys")
        actor, tenant = uuid4(), uuid4()

        def headers(**changes):
            now = int(time())
            claims = dict(iss=issuer, sub="Example-Subject", aud="api", iat=now, exp=now + 180)
            value = jwt.encode({**claims, **changes}, signing, algorithm="RS256", headers={"kid": "local"})
            return {"Authorization": "Bearer " + value, "X-Tenant-Id": str(tenant)}

        db = MagicMock()
        scope = {"healthy": True, "linked": True, "member": True}
        events = []

        def execute(statement, params=None):
            sql = str(statement)
            result = MagicMock()
            if statement is RUNTIME_CHECK:
                events.append("guard")
                result.scalar_one.return_value = scope["healthy"]
            elif "has_function_privilege" in sql and "security.my_workspaces(text)" in sql:
                events.append("directory")
                result.scalar_one.return_value = scope["directory"]
            elif sql.startswith("SET TRANSACTION"):
                assert "REPEATABLE READ, READ ONLY" in sql
                events.append("snapshot")
            elif "resolve_external_identity" in sql:
                events.append("resolve")
                assert params == {"issuer": issuer, "subject": "Example-Subject"}
                result.scalar_one_or_none.return_value = actor if scope["linked"] else None
            elif "is_tenant_member(:workspace" in sql:
                events.append("member")
                assert params == {"workspace": tenant, "actor": actor}
                result.scalar_one.return_value = scope["member"]
            elif "is_candidate_account" in sql:
                events.append("candidate")
                result.scalar_one.return_value = True
            elif "is_gig_worker_account" in sql:
                events.append("worker")
                result.scalar_one.return_value = True
            elif "set_request_context" in sql:
                events.append("context")
                assert params == {"user_id": str(actor), "tenant_id": str(tenant)}
            elif "FROM tenant.tenant" in sql:
                events.append("workspace")
                result.mappings.return_value.all.return_value = [{"id": tenant, "tenant_name": "Example"}]
            elif "INSERT INTO recruitment.application" in sql:
                events.append("submission")
                result.mappings.return_value.one_or_none.return_value = {
                    "id": uuid4(), "forms": [{"required": True, "questions": [
                        {"id": str(uuid4()), "type": "text", "required": True},
                    ]}],
                }
            elif "INSERT INTO gig.gig_application" in sql:
                events.append("application")
                result.mappings.return_value.one_or_none.return_value = {"id": uuid4()}
            elif "INSERT INTO security.audit_event" in sql:
                events.append("audit")
            else:
                raise AssertionError("Unexpected database operation")
            return result

        db.execute.side_effect = execute
        with patch("app.main.get_settings", return_value=settings):
            app = create_app()
            with TestClient(app, raise_server_exceptions=False) as client:
                app.state.session_factory = lambda: db
                yield client, headers, scope, events, key_requests, db
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=2)


@pytest.mark.parametrize(("healthy", "directory", "status"), [
    (True, True, 200), (True, False, 503), (True, None, 503), (False, True, 503),
])
def test_workspace_readiness_checks_read_only_runtime_and_directory(boundary, healthy, directory, status):
    client, _, scope, events, key_requests, _db = boundary
    scope.update(healthy=healthy, directory=directory)
    response = client.get("/health/workspace")
    assert response.status_code == status
    assert response.headers["cache-control"] == "no-store"
    assert events == ["snapshot", "guard"] + (["directory"] if healthy else [])
    assert not key_requests
    if status == 200:
        assert response.json() == {"status": "ready"}
    else:
        assert response.json()["error"]["message"] == "Workspace not ready"


def test_identity_checked_for_each_request_even_with_cached_public_keys(boundary):
    client, headers, scope, events, key_requests, db = boundary
    path = "/api/v1/tenants"
    signed = headers()
    assert client.get(path, headers=signed).status_code == 200
    assert events == ["snapshot", "guard", "resolve", "member", "context", "workspace"]
    events.clear()
    scope["member"] = False
    response = client.get(path, headers=signed)
    assert response.status_code == 403 and response.headers["cache-control"] == "no-store"
    assert events == ["snapshot", "guard", "resolve", "member"]
    events.clear()
    scope["linked"] = False
    assert client.get(path, headers=signed).status_code == 401
    assert events == ["snapshot", "guard", "resolve"]
    assert key_requests == ["/keys"]
    assert db.close.call_count == 3


def test_wrong_issuer_audience_or_expiry_never_reaches_database(boundary):
    client, headers, _, events, _, db = boundary
    for claims in ({"iss": "https://other.test"}, {"aud": "other"}, {"exp": int(time()) - 60}):
        response = client.get("/api/v1/tenants", headers=headers(**claims))
        assert response.status_code == 401
    assert not events
    db.begin.assert_not_called()


def test_readiness_and_writes_fail_before_identity_if_runtime_is_unsafe(boundary):
    client, headers, scope, events, _, db = boundary
    scope["healthy"] = False
    assert client.get("/health/live").status_code == 200
    assert client.get("/health/ready").status_code == 503
    assert events == ["snapshot", "guard"]
    events.clear()
    path = f"/api/v1/gigs/{uuid4()}/applications"
    assert client.post(path, headers=headers(), json={}).status_code == 503
    assert events == ["guard"]
    db.rollback.assert_called()
    scope["healthy"] = True
    assert client.get("/health/ready").status_code == 200


def test_commit_failure_cannot_report_a_successful_application(boundary):
    client, headers, _, events, _, db = boundary
    db.begin.return_value.__exit__.side_effect = OperationalError(None, None, Exception("internal detail"))
    response = client.post(f"/api/v1/gigs/{uuid4()}/applications", headers=headers(), json={})
    assert events == ["guard", "resolve", "worker", "context", "application", "audit"]
    assert response.status_code == 500
    assert "internal detail" not in response.text
    assert response.headers["cache-control"] == "no-store"
    assert response.json()["error"]["correlation_id"] == response.headers["x-correlation-id"]
    db.rollback.assert_called_once()
    db.close.assert_called_once()

def test_validation_errors_and_trace_ids_do_not_echo_private_inputs(boundary):
    from uuid import UUID

    client, headers, _, events, _, db = boundary
    value = "private candidate note"
    response = client.post(
        f"/api/v1/gigs/{uuid4()}/applications", json={"unrecognised": value},
        headers={**headers(), "X-Correlation-Id": value},
    )
    assert response.status_code == 422
    assert value not in response.text
    assert UUID(response.headers["x-correlation-id"])
    assert response.json()["error"]["correlation_id"] == response.headers["x-correlation-id"]
    # Request parsing can reject the payload before the handler runs.
    assert "application" not in events and "audit" not in events
    db.close.assert_called_once()
    valid = str(uuid4())
    assert client.get("/health/live", headers={"X-Correlation-Id": valid}).headers["x-correlation-id"] == valid

def test_incomplete_screening_rolls_back_an_inserted_application(boundary):
    client, headers, _, events, _, db = boundary
    response = client.post(f"/api/v1/jobs/{uuid4()}/applications", headers=headers(), json={})
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "invalid_answers"
    assert events == ["guard", "resolve", "candidate", "context", "submission"]
    db.rollback.assert_called_once()
    db.close.assert_called_once()
