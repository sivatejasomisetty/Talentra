from unittest.mock import Mock, patch
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.auth.dependencies import get_current_principal, get_db_session
from app.auth.principal import Principal
from app.core.config import Settings
from app.core.exceptions import AuthorizationError
from app.main import create_app


@pytest.mark.parametrize("member", [True, False])
def test_workspace_membership_before_context(member):
    actor, workspace = uuid4(), uuid4()
    principal = Principal("issuer", "subject", internal_user_id=actor)
    request = Mock(method="GET")
    with patch("app.auth.dependencies.transaction_scope") as scope, patch(
        "app.auth.dependencies.set_request_context"
    ) as context:
        session = scope.return_value.__enter__.return_value
        session.execute.return_value.scalar_one.return_value = member
        sessions = get_db_session(request, principal, workspace)
        if member:
            assert list(sessions) == [session]
            context.assert_called_once_with(session, actor, workspace)
        else:
            with pytest.raises(AuthorizationError):
                next(sessions)
            context.assert_not_called()
        scope.assert_called_once_with(request.app.state.session_factory, read_only=True)
        membership, = session.execute.call_args_list
        assert "is_tenant_member" in str(membership.args[0])
        assert membership.args[1] == {"workspace": workspace, "actor": actor}


def test_personal_counts_distinguish_zero_from_missing_profile():
    app = create_app()
    session = Mock()
    counts = {"applications": 0, "gig_assignments": 3, "assigned_jobs": None}
    session.execute.return_value.mappings.return_value.one.return_value = counts
    app.dependency_overrides[get_current_principal] = lambda: Principal("issuer", "subject")
    app.dependency_overrides[get_db_session] = lambda: session
    with TestClient(app) as client:
        response = client.get("/api/v1/me")
        assert response.json() == counts
        assert response.headers["cache-control"] == "no-store"
        assert "security.current_user_id()" in str(session.execute.call_args.args[0])


def test_browser_config_exposes_only_public_fields():
    with TestClient(create_app()) as client:
        response = client.get("/auth/browser")
        assert set(response.json()) <= {"authority", "client_id", "audience"}
        assert response.headers["cache-control"] == "no-store"


def workspace_settings(**changes):
    return Settings(_env_file=None, **{
        "app_env": "staging", "database_url": "", "oidc_issuer": "https://login.example/issuer",
        "oidc_jwks_url": "https://login.example/keys", "oidc_audience": "workspace",
        "oidc_browser_client_id": "public-ui", "oidc_algorithms": "RS256", **changes,
    })


def test_browser_config_works_without_legacy_dashboard():
    with patch("app.main.get_settings", return_value=workspace_settings()), patch(
        "app.main.Path.is_file", return_value=False
    ), TestClient(create_app()) as client:
        assert client.get("/auth/browser").json() == {
            "authority": "https://login.example/issuer", "audience": "workspace", "client_id": "public-ui",
        }
        assert client.get("/analytics").status_code == 404
        assert client.get("/auth/client.js").status_code == 404
        assert client.get("/health/workspace").status_code == 503


@pytest.mark.parametrize("changes", [
    {"oidc_issuer": "http://login.example"},
    {"oidc_issuer": "https://user@login.example"},
    {"oidc_issuer": "https://login.example/issuer?invalid"},
    {"oidc_issuer": "https://login.example:bad"},
    {"oidc_jwks_url": "http://127.0.0.1:9000/keys"},
    {"oidc_jwks_url": "http://login.example/keys"},
    {"oidc_browser_client_id": " "},
    {"oidc_algorithms": " , "},
    {"oidc_audience": ""},
])
def test_unusable_browser_configuration_fails_before_database_access(changes):
    with patch("app.main.get_settings", return_value=workspace_settings(**changes)), patch(
        "app.api.v1.endpoints.health.transaction_scope"
    ) as database, TestClient(create_app()) as client:
        assert client.get("/auth/browser").json() == {}
        assert client.get("/health/workspace").status_code == 503
        assert client.get("/health/live").status_code == 200
        database.assert_not_called()
