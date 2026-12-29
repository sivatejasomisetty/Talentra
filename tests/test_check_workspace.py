import argparse
import json
from unittest.mock import Mock

import pytest

from scripts import check_workspace as check


@pytest.mark.parametrize("target", [
    "http://site.example", "https://user@site.example", "https://site.example?flag",
    "https://site.example/path", "https://site.example#fragment", "https://site.example:bad",
    "https://site.example\\other", "https://site. example", "https://", "//site.example",
])
def test_preflight_rejects_non_origin_targets(target):
    with pytest.raises(argparse.ArgumentTypeError):
        check.origin(target)


@pytest.fixture()
def endpoints(monkeypatch):
    calls, override = [], {}

    def connect(host, port, timeout):
        client = Mock()

        def request(method, path, headers):
            calls.append((host, path))
            assert method == "GET" and set(headers) == {"Accept", "X-Correlation-Id"}
            trace = headers["X-Correlation-Id"]
            code = 200
            if path == "/auth/browser":
                body = {"authority": "https://identity.example", "client_id": "test", "audience": "test"}
            elif path == "/health/workspace":
                body = {"status": "ready"}
            else:
                code = 401
                body = {"error": {"code": "authentication_error", "correlation_id": trace}}
            stub = override.get((host, path), {})
            response = client.getresponse.return_value
            response.status = stub.get("status", code)
            fields = {"Cache-Control": "private, no-store", "X-Correlation-Id": trace}
            response.getheader.side_effect = {**fields, **stub.get("headers", {})}.get
            response.read.return_value = json.dumps(stub.get("body", body)).encode()

        client.request.side_effect = request
        return client

    monkeypatch.setattr(check.http.client, "HTTPSConnection", connect)
    return calls, override


def verify():
    check.check_workspace(check.origin("https://site.example/"), check.origin("https://api.example"))


def test_preflight_checks_api_and_proxied_routes(endpoints):
    calls, _ = endpoints
    verify()
    assert len(calls) == 7
    assert calls[-1] == ("api.example", "/health/workspace")
    assert sum(host == "site.example" and path.startswith("/api/v1/") for host, path in calls) == 4


@pytest.mark.parametrize(("host", "path", "stub"), [
    ("api", "/auth/browser", {"body": {"unexpected": "redaction-sentinel"}}),
    ("site", "/auth/browser", {"body": {}}),
    ("site", "/api/v1/me", {"status": 200}),
    ("site", "/api/v1/me", {"status": 302}),
    ("site", "/api/v1/me", {"headers": {"Cache-Control": "public"}}),
    ("site", "/api/v1/me", {"headers": {"X-Correlation-Id": "old"}}),
    ("site", "/api/v1/me", {"body": {"error": "redaction-sentinel"}}),
    ("api", "/health/workspace", {"status": 503}),
    ("api", "/health/workspace", {"body": {"status": "alive"}}),
])
def test_preflight_fails_closed_without_echoing_responses(endpoints, host, path, stub):
    _, override = endpoints
    override[(host + ".example", path)] = stub
    with pytest.raises(check.CheckFailed) as failure:
        verify()
    assert "redaction-sentinel" not in str(failure.value)
