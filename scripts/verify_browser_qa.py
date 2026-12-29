"""Opt-in loopback test for an approved, seeded V031 disposable QA database.

Only the external identity provider is simulated. Browser calls use the
production Next build, FastAPI and the actual restricted PostgreSQL login.
"""
import argparse
import base64
import csv
from contextlib import contextmanager
from datetime import datetime, timezone
from getpass import getpass, GetPassWarning
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
from pathlib import Path
import secrets
import subprocess
import sys
import threading
import time
from urllib.parse import parse_qs, urlencode, urlsplit
import warnings

import jwt
from cryptography.hazmat.primitives.asymmetric import rsa
import psycopg
from sqlalchemy.engine import URL

from check_workspace import check_workspace, origin
from verify_release import API, HOST, ROOT, environment, get, serve, staged_site


DB = "talentra_restore_qa"
PORT = 55439
ACTORS = (1, 2, 3, 4, 5, 6, 7, 8)
CLIENT = "talentra-browser-qa"
AUDIENCE = "talentra-api-qa"


def uid(n):
    return f"00000000-0000-4000-8000-{n:012d}"


class VerificationError(RuntimeError):
    """Safe diagnostic. Never pass raw issuer, browser or database content."""


def require(ok, label):
    if not ok:
        raise VerificationError(label)


def check_fixture(db):
    require((db.info.host, db.info.port, db.info.dbname, db.info.user) ==
            (HOST, PORT, DB, "postgres"), "Unexpected QA connection")
    require(db.execute("SELECT ssl FROM pg_stat_ssl WHERE pid=pg_backend_pid()").fetchone() == (True,),
            "TLS required for QA")
    require(db.execute("SELECT current_database(), inet_server_addr()::text, inet_server_port(), current_user")
            .fetchone() == (DB, HOST + "/32", PORT, "postgres"), "Unexpected database server")
    versions = list(db.execute("SELECT version FROM public.tal_schema_migration ORDER BY version"))
    require(versions == [(f"V{i:03}",) for i in range(1, 32)], "Expected exact V031 schema")
    tenants = list(db.execute("SELECT id::text,tenant_code FROM tenant.tenant ORDER BY id"))
    require(tenants == [(uid(101), "DEMO-UNI"), (uid(102), "DEMO-EMP")], "Expected demo tenants only")
    users = list(db.execute("""SELECT id::text, external_auth_issuer IS NULL AND external_auth_subject IS NULL
                               FROM identity.user_account ORDER BY id"""))
    require(users == [(uid(i), True) for i in ACTORS], "Expected eight unlinked demo users only")
    require(db.execute("SELECT count(*) FROM recruitment.application").fetchone() == (1,),
            "Expected a fresh one-application fixture")


@contextmanager
def bindings(db, issuer):
    check_fixture(db)
    with db.transaction():
        for i in ACTORS:
            changed = db.execute("""UPDATE identity.user_account
                SET external_auth_issuer=%s, external_auth_subject=%s
                WHERE id=%s AND external_auth_issuer IS NULL AND external_auth_subject IS NULL""",
                (issuer, str(i), uid(i)))
            require(changed.rowcount == 1, "Fixture changed during setup")
    try:
        yield
    finally:
        with db.transaction():
            for i in ACTORS:
                db.execute("""UPDATE identity.user_account
                    SET external_auth_issuer=NULL, external_auth_subject=NULL
                    WHERE id=%s AND external_auth_issuer=%s AND external_auth_subject=%s""",
                    (uid(i), issuer, str(i)))
        check_fixture(db)
        print("Removed temporary QA identity mappings", flush=True)


@contextmanager
def key_service(key):
    jwk = jwt.algorithms.RSAAlgorithm.to_jwk(key.public_key(), as_dict=True)
    payload = json.dumps({"keys": [dict(jwk, use="sig", kid="qa", alg="RS256")]}).encode()

    class Keys(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path != "/keys":
                return self.send_error(404)
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

        def log_message(self, *args):
            pass

    with HTTPServer((HOST, 0), Keys) as server:
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://{HOST}:{server.server_port}/keys"
        finally:
            server.shutdown()
            thread.join()


@contextmanager
def api_server(env, issuer, keys, password, cert):
    import socket
    with socket.socket() as probe:
        probe.bind((HOST, 0))
        port = probe.getsockname()[1]
    url = URL.create("postgresql+psycopg", username="talentra_app", password=password,
                     host=HOST, port=PORT, database=DB,
                     query={"sslmode": "verify-full", "sslrootcert": str(cert)})
    config = dict(env, DATABASE_URL=url.render_as_string(hide_password=False),
                  OIDC_ISSUER=issuer, OIDC_BROWSER_CLIENT_ID=CLIENT, OIDC_AUDIENCE=AUDIENCE,
                  OIDC_JWKS_URL=keys, OIDC_ALGORITHMS="RS256", DB_POOL_SIZE="1", DB_MAX_OVERFLOW="0",
                  LOG_LEVEL="WARNING")
    server = subprocess.Popen([sys.executable, "-m", "uvicorn", "app.main:app", "--host", HOST,
                               "--port", str(port), "--no-access-log"], cwd=API, env=config,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        deadline = time.monotonic() + 45
        while time.monotonic() < deadline and server.poll() is None:
            try:
                if get(port, "/health/ready")[0] == 200:
                    break
            except OSError:
                pass
            time.sleep(0.25)
        else:
            raise VerificationError("Restricted API login not ready")
        require(json.loads(get(port, "/auth/browser")[1]).get("authority") == issuer,
                "Unexpected API identity configuration")
        yield f"http://{HOST}:{port}"
    finally:
        if server.poll() is None:
            server.terminate()
            try:
                server.wait(timeout=8)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait()


def challenge(verifier):
    digest = hashlib.sha256(verifier.encode("ascii")).digest()
    return base64.urlsafe_b64encode(digest).rstrip(b"=").decode()


def identity_route(issuer, origin, key, actor):
    """Exercise the browser's code exchange, including its state and PKCE."""
    codes = {}
    headers = {"access-control-allow-origin": origin}

    def handler(route):
        req = route.request
        url = urlsplit(req.url)
        if url.path == "/.well-known/openid-configuration":
            return route.fulfill(headers=headers, json=dict(issuer=issuer,
                                 authorization_endpoint=issuer + "/authorize", token_endpoint=issuer + "/token"))
        if url.path == "/authorize":
            params = dict(parse_qs(url.query))
            expected = dict(client_id=CLIENT, audience=AUDIENCE, redirect_uri=origin + "/",
                            response_type="code", code_challenge_method="S256", response_mode="fragment")
            require(all(params.get(k) == [v] for k, v in expected.items()), "Invalid authorization parameters")
            code = secrets.token_urlsafe(32)
            codes[code] = (params["code_challenge"][0], params.get("nonce", [None])[0])
            fragment = urlencode(dict(code=code, state=params["state"][0]))
            return route.fulfill(status=302, headers={"location": origin + "/#" + fragment})
        if url.path == "/token" and req.method == "POST":
            params = parse_qs(req.post_data or "")
            expected, nonce = codes.pop(params["code"][0])
            require(params.get("client_id") == [CLIENT] and params.get("redirect_uri") == [origin + "/"]
                    and params.get("grant_type") == ["authorization_code"]
                    and challenge(params["code_verifier"][0]) == expected, "Invalid code exchange")
            now = int(time.time())

            def signed(aud, **extra):
                claims = dict(iss=issuer, sub=str(actor), aud=aud, iat=now, exp=now + 180, **extra)
                return jwt.encode(claims, key, algorithm="RS256", headers={"kid": "qa"})

            return route.fulfill(headers=headers, json=dict(
                id_token=signed(CLIENT, **({"nonce": nonce} if nonce else {})),
                access_token=signed(AUDIENCE), expires_in=180, scope="openid", token_type="Bearer"))
        route.abort()

    return handler


def check_category_download(page):
    page.get_by_role("link", name="Demand", exact=True).click()
    panel = page.get_by_role("region", name="Job category analysis")
    with page.expect_download() as download:
        with page.expect_response("**/api/v1/analytics/overview?role=recruiter") as refreshed:
            panel.get_by_role("button", name="Export CSV").click()
    report = refreshed.value.json()
    with download.value.path().open(encoding="utf8", newline="") as stream:
        rows = list(csv.DictReader(stream))
    expected = {(item["month"], item["label"]): (item["value"], item["joined"])
                for item in report["category_months"]}
    actual = {(row["Month UTC"], row["Category"]): (int(row["Applications"]), int(row["Marked joined"]))
              for row in rows}
    require(rows and len(rows) == len(actual), "Repeated or missing category output")
    require({key: pair for key, pair in actual.items() if pair != (0, 0)} == expected,
            "Category CSV differs from authorised overview")
    require(report["report_role"] == "recruiter" and all(
        row["Report role"] == "recruiter" and
        datetime.fromisoformat(row["Snapshot UTC"]) == datetime.fromisoformat(report["snapshot_at"])
        for row in rows), "Category scope or timestamp differs")
    print("Category export matched the refreshed recruiter overview", flush=True)


def check_progression_download(page):
    with page.expect_download() as download:
        with page.expect_response("**/api/v1/analytics/progression?days=90&role=recruiter") as refreshed:
            page.get_by_role("button", name="Refresh and export CSV").click()
    report = refreshed.value.json()
    require(report["report_role"] == "recruiter", "Export crossed role scope")
    with download.value.path().open(encoding="utf8", newline="") as stream:
        rows = list(csv.DictReader(stream))
    by_metric = {row["Metric"]: row for row in rows}
    require(len(rows) == len(by_metric), "Repeated progression metric")
    require(report["submitted"] == int(by_metric["Submitted"]["Value"]) == 1, "CSV count differs")
    cutoff = datetime.fromisoformat(report["as_of"])
    require(all(datetime.fromisoformat(row["Through UTC inclusive"]) == cutoff and
                datetime.fromisoformat(row["From UTC inclusive"]) == datetime.fromisoformat(report["since"])
                for row in rows), "CSV cutoff differs")
    for stage in report["stages"]:
        for label, field in (("Reached ", "reached"), ("Current ", "current")):
            require(int(by_metric[label + stage["key"]]["Numerator"]) == stage[field],
                    "CSV stage count differs")
    for point in report["speed"]["milestones"]:
        row = by_metric[f"Join by day {point['day']}"]
        require(int(row["Numerator"]) == point["joined"] and int(row["Denominator"]) == point["eligible"],
                "CSV deadline cohort differs")
    print("Progression export matched the refreshed API window, eight stages and four deadlines", flush=True)


def journeys(browser, origin, issuer, key):
    # Billing uses the seeded tenant administrator's existing entitlement.
    # Neither the issuer nor the browser assigns a membership or a role.
    scenarios = [
        ("Recruiter", 5, "", "analytics/overview", ".feature"),
        ("Candidate", 7, "candidate", "jobs", "[aria-label='Hiring actions'] article"),
        ("Employer admin", 4, "", "analytics/overview", ".feature"),
        ("Student", 7, "", "campus/me", "[aria-label='Placement permissions'] h3"),
        ("Placement officer", 3, "", "campus/overview", "[aria-label='Placement report']"),
        ("Consultant", 6, "", "consulting", ".marketplace"),
        ("Gig worker", 8, "gig_worker", "gigs", ".marketplace"),
        ("Billing admin", 4, "billing_admin", "billing", ".operations h3"),
        ("Workspace admin", 4, "", "analytics/overview", ".feature"),
        ("Platform admin", 1, "", "platform/checks", ".operations h3"),
    ]
    results = []
    cases = [(label, actor, invite, endpoint, selector, 102, label)
             for label, actor, invite, endpoint, selector in scenarios]
    cases.extend([
        ("Recruiter", 7, "recruiter", "analytics/overview", None, 102, "Candidate opening recruiter analytics"),
        ("Recruiter", 5, "recruiter", "analytics/overview", None, 101, "Recruiter switching to another tenant"),
        ("Billing admin", 5, "billing_admin", "billing", None, 102, "Recruiter opening billing"),
    ])
    for label, actor, invite, endpoint, selector, tenant, name in cases:
        denied = selector is None
        print("Checking", name, flush=True)
        context = browser.new_context(viewport={"width": 390, "height": 860})
        try:
            page = context.new_page()
            page.set_default_timeout(15000)
            errors = []
            observed = set()
            page.on("pageerror", lambda _: errors.append("browser"))
            identity = identity_route(issuer, origin, key, actor)

            def dispatch(route):
                request = route.request
                if request.url.startswith(issuer + "/"):
                    return identity(route)
                if request.url.startswith(origin + "/") and request.method in ("GET", "HEAD"):
                    return route.continue_()
                errors.append("Unexpected destination or method")
                return route.abort()

            page.route("**/*", dispatch)

            def observe(response):
                url = urlsplit(response.url)
                if response.url.startswith(origin + "/api/"):
                    observed.add(url.path)
                    if (response.request.method != "GET" or
                            "no-store" not in response.headers.get("cache-control", "") or
                            response.status != (403 if denied else 200)):
                        errors.append(f"{url.path.split('/')[3]} HTTP {response.status}")

            page.on("response", observe)
            if invite:
                page.goto(f"{origin}/login#join?role={invite}&workspace={uid(tenant)}")
            else:
                page.goto(origin)
                page.get_by_role("link", name=label, exact=True).click()
            page.get_by_role("button", name=label, exact=True).and_(
                page.locator('[aria-pressed="true"]')).wait_for()
            with page.expect_response(lambda r: urlsplit(r.url).path == "/api/v1/" + endpoint) as call:
                page.locator(".enter").click()
            response = call.value
            require(response.status == (403 if denied else 200), f"{label} HTTP {response.status}")
            if denied:
                page.get_by_text("Could not open this workspace" if label == "Recruiter"
                                 else "Report unavailable").wait_for()
                require(page.locator(".feature,.operations h3").count() == 0, "Denied report still visible")
            else:
                page.locator(selector).first.wait_for()
                if endpoint == "analytics/overview":
                    role = {"Employer admin": "employer_admin", "Workspace admin": "tenant_admin",
                            "Recruiter": "recruiter"}[label]
                    require(response.json()["report_role"] == role, "Unexpected report role")
                    require(response.json()["metrics"]["applications"] == 1, "Unexpected application count")
                    require(page.locator("#headline").inner_text() == "1", "Rendered count differs")
                if label == "Recruiter":
                    require(response.json()["metrics"]["registered_candidates"] is None
                            and not response.json()["registrations_by_month"],
                            "Recruiter received tenant-wide affiliations")
                    page.get_by_text("Nila Analytics", exact=True).first.wait_for()
                    page.get_by_text("Graduate Software Engineer", exact=False).first.wait_for()
                    page.get_by_text("Review applications", exact=False).first.click()
                    page.get_by_role("region", name="Visible applications by current stage").wait_for()
                    with page.expect_response("**/api/v1/analytics/progression?days=90&role=recruiter") as report:
                        page.get_by_role("link", name="Progression", exact=True).click()
                    require(report.value.json()["submitted"] == 1, "Progression total differs")
                    page.get_by_role("region", name="Hiring speed").wait_for()
                    page.get_by_text("0 h", exact=True).first.wait_for()
                    check_progression_download(page)
                    page.get_by_role("link", name="Top jobs", exact=True).click()
                    capacity = page.get_by_role("region", name="Posting capacity")
                    capacity.wait_for()
                    postings = response.json()["top_jobs_by_applications"]
                    require(postings and len(postings) == capacity.locator("article").count(),
                            "Top postings differ from recruiter overview")
                    for posting in postings:
                        line = " · ".join((posting["reference"], posting["city"], posting["status"]))
                        row = capacity.locator("article").filter(has=page.get_by_text(line, exact=True))
                        row.get_by_text(f'{posting["joined"]:,} joined · {posting["positions"]:,} positions',
                                        exact=True).wait_for()
                    check_category_download(page)
                if label == "Platform admin":
                    page.get_by_text("Restricted database role", exact=True).wait_for()
                    require(response.json()["restricted"], "Unexpected runtime role")
                if label == "Billing admin":
                    page.get_by_text("Billing activity", exact=True).wait_for()
                if label in ("Gig worker", "Consultant"):
                    marketplace = page.locator(".marketplace")
                    if response.json():
                        marketplace.locator("article").first.wait_for()
                    else:
                        marketplace.get_by_text("No records in this workspace yet.").wait_for()
                if label in ("Recruiter", "Workspace admin", "Employer admin", "Placement officer", "Consultant"):
                    require("/api/v1/me/workspaces" in observed, "Missing directory lookup")
            require(page.evaluate("document.documentElement.scrollWidth <= innerWidth"), "Horizontal overflow")
            page.get_by_role("button", name="End local session", exact=True).click()
            page.locator(".homeSign").wait_for()
            require(page.locator(".feature,.operations,.marketplace").count() == 0, "Session content remained")
            require(not errors, "Unexpected browser or API response")
            # Whitelist scenario metadata only. No identifiers, headers or response bodies.
            results.append(dict(scenario=name, status=response.status, entry="invitation" if invite else "home"))
        finally:
            context.close()
    return results


def verify(db, password, cert):
    from playwright.sync_api import sync_playwright
    env = environment()
    check_fixture(db)
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    issuer = "https://" + secrets.token_hex(16) + ".invalid"
    with key_service(key) as keys, api_server(env, issuer, keys, password, cert) as api:
        with staged_site(env, api) as (build, config), serve(build, config) as port:
            check_workspace(origin(f"http://{HOST}:{port}"), origin(api))
            with sync_playwright() as playwright:
                browser = playwright.chromium.launch(channel="chrome")
                try:
                    with bindings(db, issuer):
                        results = journeys(browser, f"http://{HOST}:{port}", issuer, key)
                finally:
                    browser.close()
    print("Ten role views and three denied requests passed", flush=True)
    return dict(schema="V031", checked_at=datetime.now(timezone.utc).isoformat(timespec="seconds"),
                scenarios=results)


def save_report(report):
    folder = ROOT / "benchmark-results"
    folder.mkdir(exist_ok=True)
    output = folder / "local-browser-qa.json"
    output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf8")
    print("Saved local-browser-qa.json")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root-cert", type=Path, required=True)
    args = parser.parse_args()
    cert = args.root_cert.resolve(strict=True)
    warnings.simplefilter("error", GetPassWarning)
    print(f"V031 demo only: {HOST}:{PORT} / {DB}. This test temporarily links eight demo identities.")
    with psycopg.connect(host=HOST, port=PORT, dbname=DB, user="postgres",
                         password=getpass("QA setup password (hidden): "), connect_timeout=5,
                         sslmode="verify-full", sslrootcert=str(cert), autocommit=True) as db:
        save_report(verify(db, getpass("QA application password (hidden): "), cert))


if __name__ == "__main__":
    try:
        main()
    except VerificationError as exc:
        print("Browser QA failed.", exc, file=sys.stderr)
        sys.exit(1)
    except Exception as exc:
        # Browser exception details can contain authorization redirect fragments.
        print("Browser QA failed.", type(exc).__name__, file=sys.stderr)
        sys.exit(1)
