from unittest.mock import Mock, patch
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.auth.dependencies import get_current_principal, get_db_session
from app.auth.principal import Principal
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
