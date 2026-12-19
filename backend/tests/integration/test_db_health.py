import os

import pytest
from fastapi.testclient import TestClient

from app.main import create_app


@pytest.mark.skipif(
    not os.environ.get("RUN_LIVE_DB_TESTS"),
    reason="Set RUN_LIVE_DB_TESTS=1 with talentra_app DATABASE_URL to run live DB integration tests.",
)
def test_health_ready_live_db() -> None:
    app = create_app()
    with TestClient(app) as client:
        res = client.get("/health/ready")
        assert res.status_code == 200
        assert res.json() == {"status": "ready"}
