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
            elif path == "/health/live":
                body = {"status": "alive"}
            elif path in ("/health/ready", "/health/workspace"):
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
    assert len(calls) == 9
    assert ("api.example", "/health/workspace") in calls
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


@pytest.mark.parametrize("offline", [False, True])
def test_monitor_independent_results(endpoints, monkeypatch, capsys, offline):
    calls, override = endpoints
    monkeypatch.setattr("sys.argv", ["check_workspace", "--site", "https://site.example",
                                     "--api", "https://api.example", "--json"])
    if offline:
        override["api.example", "/health/ready"] = {"status": 503}
        override["api.example", "/health/workspace"] = {"status": 503}
        override["site.example", "/api/v1/me"] = {"body": {"error": "redaction-sentinel"}}
    with pytest.raises(SystemExit) as exit_status:
        check.main()
    assert exit_status.value.code == int(offline)
    output = capsys.readouterr().out
    assert all(word not in output for word in ("redaction-sentinel", ".example", "client_id"))
    report = json.loads(output)
    assert report["ok"] == (not offline)
    assert report["checked_at"].endswith("+00:00")
    assert len(calls) == len(report["checks"]) == 9
    assert all(result["elapsed_ms"] >= 0 for result in report["checks"].values())
    failed = {name for name, result in report["checks"].items() if not result["ok"]}
    assert failed == ({"ready", "workspace", "me"} if offline else set())
