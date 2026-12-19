from uuid import UUID

import pytest
from fastapi.testclient import TestClient

from app.auth.oidc import OIDCTokenVerifier
from app.core.config import Settings
from app.core.exceptions import AuthenticationError, ServiceUnavailableError
from app.core.logging import redact_sensitive
from app.main import create_app


def test_settings_rejects_non_tls_database_url() -> None:
    with pytest.raises(ValueError, match="TLS"):
        Settings(database_url="postgresql+psycopg://user:pass@localhost:5432/talentradb")


def test_settings_accepts_tls_database_url() -> None:
    s = Settings(database_url="postgresql+psycopg://user:pass@ep-test-pooler.neon.tech/talentradb?sslmode=require")
    assert s.database_url.endswith("sslmode=require")


def test_logging_redacts_secrets_and_urls() -> None:
    raw = "Failed connecting to postgresql+psycopg://talentra_app:supersecret@host/db?sslmode=require with Bearer abc.def.ghi"
    cleaned = redact_sensitive(raw)
    assert "supersecret" not in cleaned
    assert "abc.def.ghi" not in cleaned
    assert "[REDACTED]" in cleaned


def test_oidc_verifier_fails_closed_when_unconfigured() -> None:
    verifier = OIDCTokenVerifier(Settings())
    with pytest.raises(ServiceUnavailableError):
        verifier.verify_bearer_token("dummy.jwt.token")


def test_health_live_and_openapi_and_fail_closed_auth() -> None:
    app = create_app()
    with TestClient(app) as client:
        live = client.get("/health/live")
        assert live.status_code == 200
        assert live.json() == {"status": "alive"}
        assert "X-Correlation-Id" in live.headers

        openapi = client.get("/openapi.json")
        assert openapi.status_code == 200
        assert "/api/v1/me" in openapi.json()["paths"]

        me_no_auth = client.get("/api/v1/me")
        assert me_no_auth.status_code == 401

        me_with_token_unconfigured = client.get("/api/v1/me", headers={"Authorization": "Bearer fake-token"})
        assert me_with_token_unconfigured.status_code == 503


def test_invalid_tenant_header_rejected() -> None:
    from app.auth.dependencies import get_requested_tenant_id

    assert get_requested_tenant_id(None) is None
    assert get_requested_tenant_id("00000000-0000-4000-8000-000000000102") == UUID(
        "00000000-0000-4000-8000-000000000102"
    )
    with pytest.raises(AuthenticationError):
        get_requested_tenant_id("not-a-uuid")
