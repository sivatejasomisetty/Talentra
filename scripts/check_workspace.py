"""Check an approved Talentra site and API without sending a credential."""
import argparse
from datetime import datetime, timezone
import http.client
import json
from time import monotonic
from urllib.parse import urlsplit
from uuid import uuid4


class CheckFailed(Exception):
    pass


def origin(value):
    try:
        parsed = urlsplit(value)
        if (parsed.hostname and parsed.username is None and parsed.port != 0
                and parsed.path in ("", "/")
                and not any(c.isspace() or c in "\\?#" or ord(c) < 32 for c in value)
                and (parsed.scheme == "https" or (
                    parsed.scheme == "http" and parsed.hostname in ("127.0.0.1", "::1")))):
            return parsed
    except ValueError:
        pass
    raise argparse.ArgumentTypeError("Use an HTTPS origin without a path, credentials or query.")


def read_json(target, path, label, expected):
    connection = http.client.HTTPSConnection if target.scheme == "https" else http.client.HTTPConnection
    client = connection(target.hostname, target.port, timeout=10)
    trace = str(uuid4())
    try:
        # No redirects, cookie jar, ambient authorization or response logging.
        client.request("GET", path, headers={"X-Correlation-Id": trace, "Accept": "application/json"})
        response = client.getresponse()
        directives = response.getheader("Cache-Control", "").lower().split(",")
        if response.status != expected:
            raise CheckFailed(f"{label} returned HTTP {response.status}, expected {expected}")
        if "no-store" not in {directive.strip() for directive in directives}:
            raise CheckFailed(f"{label} lacks no-store")
        if response.getheader("X-Correlation-Id") != trace:
            raise CheckFailed(f"{label} did not return the request correlation ID")
        data = response.read(16385)
        if len(data) > 16384:
            raise CheckFailed(f"{label} returned an unexpected payload")
        payload = json.loads(data)
        if not isinstance(payload, dict):
            raise CheckFailed(f"{label} returned an unexpected response")
        if expected == 401 and (not isinstance(payload.get("error"), dict)
                                or payload["error"].get("code") != "authentication_error"
                                or payload["error"].get("correlation_id") != trace):
            raise CheckFailed(f"{label} did not return the API authentication error")
        return payload
    except (http.client.HTTPException, OSError, ValueError, RecursionError) as exc:
        raise CheckFailed(f"{label} connection or response failed") from exc
    finally:
        client.close()


def workspace_report(site, api):
    checked = datetime.now(timezone.utc).isoformat()
    checks = {}

    def probe(name, target, path, expected, validate=None):
        started = monotonic()
        result = checks[name] = {"ok": False}
        try:
            payload = read_json(target, path, name, expected)
            if validate:
                validate(payload)
            result["ok"] = True
            return payload
        except CheckFailed as exc:
            result["reason"] = str(exc)
        finally:
            result["elapsed_ms"] = round((monotonic() - started) * 1000)

    for endpoint, status in (("live", "alive"), ("ready", "ready"), ("workspace", "ready")):
        def validate_health(payload, expected=status):
            if payload != {"status": expected}:
                raise CheckFailed("Unexpected health response")

        probe(endpoint, api, "/health/" + endpoint, 200, validate_health)

    def validate_settings(settings):
        if (set(settings) != {"authority", "client_id", "audience"}
                or not all(isinstance(v, str) and v.strip() for v in settings.values())
                or not settings["authority"].startswith("https://")):
            raise CheckFailed("Invalid browser settings")

    direct = probe("api_settings", api, "/auth/browser", 200, validate_settings)
    proxied = probe("site_settings", site, "/auth/browser", 200, validate_settings)
    if direct and proxied and direct != proxied:
        checks["site_settings"].update(ok=False, reason="Site and API browser settings differ")

    for name, route in (("me", "me"), ("directory", "me/workspaces?role=recruiter"),
                        ("overview", "analytics/overview?role=recruiter"),
                        ("progression", "analytics/progression?days=90&role=recruiter")):
        probe(name, site, "/api/v1/" + route, 401)
    return {"checked_at": checked, "ok": all(c["ok"] for c in checks.values()), "checks": checks}


def require_success(report):
    failures = [f"{name} ({result['reason']})" for name, result in report["checks"].items()
                if not result["ok"]]
    if failures:
        raise CheckFailed(", ".join(failures))


def check_workspace(site, api):
    require_success(workspace_report(site, api))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=origin, required=True)
    parser.add_argument("--api", type=origin, required=True)
    parser.add_argument("--json", action="store_true", help="Emit one credential-free monitoring sample")
    args = parser.parse_args()
    report = workspace_report(args.site, args.api)
    if args.json:
        print(json.dumps(report))
        raise SystemExit(0 if report["ok"] else 1)
    try:
        require_success(report)
    except CheckFailed as exc:
        raise SystemExit(f"Workspace check failed. {exc}") from None
    print("Browser settings, four anonymous denials, database guard and directory privilege passed.")
    print("External login and tenant-specific authorisation still need signed-in checks.")


if __name__ == "__main__":
    main()
