"""Check an approved Talentra site and API without sending a credential."""
import argparse
import http.client
import json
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


def check_routes(site, api):
    settings = read_json(api, "/auth/browser", "API browser settings", 200)
    if (set(settings) != {"authority", "client_id", "audience"}
            or not all(isinstance(v, str) and v.strip() for v in settings.values())
            or not settings["authority"].startswith("https://")):
        raise CheckFailed("API browser settings are missing or contain unexpected fields")
    if read_json(site, "/auth/browser", "Site browser settings", 200) != settings:
        raise CheckFailed("Site and API browser settings differ")
    for route in ("me", "me/workspaces?role=recruiter", "analytics/overview?role=recruiter",
                  "analytics/progression?days=90&role=recruiter"):
        read_json(site, "/api/v1/" + route, route, 401)


def check_workspace(site, api):
    check_routes(site, api)
    if read_json(api, "/health/workspace", "Workspace readiness", 200) != {"status": "ready"}:
        raise CheckFailed("Unexpected workspace readiness result")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=origin, required=True)
    parser.add_argument("--api", type=origin, required=True)
    args = parser.parse_args()
    try:
        check_workspace(args.site, args.api)
    except CheckFailed as exc:
        raise SystemExit(f"Workspace check failed. {exc}") from None
    print("Browser settings, four anonymous denials, database guard and directory privilege passed.")
    print("External login and tenant-specific authorisation still need signed-in checks.")


if __name__ == "__main__":
    main()
