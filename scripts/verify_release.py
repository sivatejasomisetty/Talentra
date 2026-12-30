"""Test both Next builds and the API offline. No database or login credentials required."""
from contextlib import contextmanager, nullcontext
import http.client
import json
import os
from pathlib import Path
import secrets
import shutil
import socket
import subprocess
import sys
from tempfile import TemporaryDirectory
import time

if __package__:
    from .check_workspace import origin, read_json, workspace_report
    from .package_api import build_wheel
else:
    from check_workspace import origin, read_json, workspace_report
    from package_api import build_wheel

ROOT = Path(__file__).resolve().parents[1]
SITE = ROOT / "frontend"
API = ROOT / "backend"
NEXT = SITE / "node_modules/next/dist/bin/next"
HOST = "127.0.0.1"
FIXTURE_ORIGIN = "http://127.0.0.1:1"
PROXIES = {
    "/api/v1/me/workspaces",
    "/auth/browser", "/api/v1/me", "/api/v1/tenants", "/api/v1/billing",
    "/api/v1/platform/checks", "/api/v1/gigs/:path*", "/api/v1/consulting/:path*",
    "/api/v1/employer/:path*", "/api/v1/candidates/me", "/api/v1/candidates/me/phone", "/api/v1/applications/:path*",
    "/api/v1/jobs/:path*", "/api/v1/recruiter/jobs/:path*", "/api/v1/analytics/overview",
    "/api/v1/analytics/progression", "/api/v1/campus/:path*",
}


def environment():
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith(
        ("PG", "OIDC_", "TALENTRA_", "NEXT_PUBLIC_", "VERCEL", "RUN_LIVE_DB_TESTS")
    )}
    # Override any settings loaded by the backend's local development dotenv.
    env.update(APP_ENV="development", DATABASE_URL="", OIDC_ISSUER="", OIDC_BROWSER_CLIENT_ID="", OIDC_AUDIENCE="",
               OIDC_JWKS_URL="", NEXT_TELEMETRY_DISABLED="1", TALENTRA_LOCAL_EVIDENCE="0",
               TALENTRA_API_ORIGIN="", TALENTRA_DEMO_PASSWORD="", PYTHONUTF8="1")
    return env


def run(*args, env, cwd=ROOT, timeout=300):
    subprocess.run(args, check=True, cwd=cwd, env=env, timeout=timeout)


def verify_routes(build, private, origin=FIXTURE_ORIGIN):
    rules = json.loads((build / ".next/routes-manifest.json").read_text(encoding="utf8"))["rewrites"]
    routes = rules["beforeFiles"]
    expected = PROXIES if private else set()
    if (rules["afterFiles"] or rules["fallback"] or len(routes) != len(expected)
            or {r["source"] for r in routes} != expected
            or any(r["destination"] != origin + r["source"] for r in routes)):
        raise RuntimeError("Unexpected API rewrite surface")


def get(port, path):
    conn = http.client.HTTPConnection(HOST, port, timeout=5)
    try:
        conn.request("GET", path)
        response = conn.getresponse()
        return response.status, response.read()
    finally:
        conn.close()


@contextmanager
def serve(build, env):
    with socket.socket() as probe:
        probe.bind((HOST, 0))
        port = probe.getsockname()[1]
    # Run node directly so the process we stop is exactly the server we started.
    server = subprocess.Popen(["node", NEXT, "start", "-H", HOST, "-p", str(port)],
                              cwd=build, env=env, stdout=subprocess.DEVNULL)
    try:
        deadline = time.monotonic() + 60
        while time.monotonic() < deadline and server.poll() is None:
            try:
                status, _ = get(port, "/login")
            except OSError:
                status = None
            if status == 200 and server.poll() is None:
                yield port
                return
            time.sleep(0.2)
        raise RuntimeError("Local Next server did not start")
    finally:
        if server.poll() is None:
            server.terminate()
            try:
                server.wait(timeout=8)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait()


def verify_public(port):
    for path in ("/", "/simulation", "/benchmark", "/evidence", "/insights", "/studio", "/login"):
        if get(port, path)[0] != 200:
            raise RuntimeError(f"Public page failed at {path}")
    status, config = get(port, "/auth/browser")
    if status != 200 or json.loads(config) != {}:
        raise RuntimeError("Unexpected public sign-in configuration")
    for path in ("/api/v1/me", "/api/v1/me/workspaces", "/api/v1/billing", "/api/v1/gigs", "/api/v1/platform/checks",
                 "/api/v1/campus/me", "/api/v1/campus/overview"):
        if get(port, path)[0] != 404:
            raise RuntimeError(f"Private route exposed at {path}")


def verify_trial(build, env):
    # Exercise the local-only file reader in staging, never in the checkout.
    folder = build.parent / "benchmark-results"
    folder.mkdir()
    def side(ms):
        return dict(samples=[ms]*5, p50=ms, p95=ms, p99=ms, private="do-not-send",
                    buffers=dict(hits=10, reads=15, temp_reads=0, temp_writes=2))
    trial = dict(kind="recruiter-paired-v1", same_counts=True, jobs=81, applications=904,
                 rows=50, captured="2026-12-28T00:00:00Z", baseline=side(55), candidate=side(64))
    (folder / "recruiter.json").write_text(json.dumps(dict(status="pass", trial=trial)), encoding="utf8")
    local = {**env, "TALENTRA_LOCAL_EVIDENCE": "1"}
    with serve(build, local) as port:
        status, html = get(port, "/evidence")
        if status != 200 or b"do-not-send" in html or b"Local paired comparison" not in html:
            raise RuntimeError("Incorrect projection of local timings")
        run("node", API / "tests/evidence.cjs",
            env={**env, "TEST_ORIGIN": f"http://{HOST}:{port}", "TEST_PAIRED": "1"})
    with serve(build, {**local, "VERCEL": "1"}) as port:
        status, html = get(port, "/evidence")
        if status != 200 or b"Local paired comparison" in html or b"Saved baseline only" not in html:
            raise RuntimeError("Hosted site must ignore the workstation timing capture")


@contextmanager
def staged_site(env, origin=""):
    config = {**env, "TALENTRA_API_ORIGIN": origin}
    # Nested staging lets Node find installed dependencies without using the
    # developer's .next directory, .env files, or local benchmark captures.
    with TemporaryDirectory(prefix=".release-", dir=SITE) as temporary:
        build = Path(temporary) / "site"
        build.mkdir()
        for folder in ("app", "public"):
            shutil.copytree(SITE / folder, build / folder)
        for name in ("next.config.mjs", "prepare-report.mjs", "package.json"):
            shutil.copyfile(SITE / name, build / name)
        run("node", "prepare-report.mjs", cwd=build, env=config)
        run("node", NEXT, "build", "--webpack", cwd=build, env=config)
        verify_routes(build, bool(origin), origin)
        yield build, config


@contextmanager
def packaged_api(env):
    """Run an installed wheel away from the checkout and without database credentials."""
    with TemporaryDirectory(prefix="talentra-service-") as tmp:
        folder = Path(tmp)
        wheel = build_wheel(folder)
        config = dict(env, APP_ENV="staging", PYTHONPATH="", DATABASE_URL="",
                      OIDC_ISSUER="https://provider.invalid", OIDC_BROWSER_CLIENT_ID="browser",
                      OIDC_AUDIENCE="talentra", OIDC_JWKS_URL="https://provider.invalid/keys")
        install = folder / "install"
        run(sys.executable, "-m", "pip", "--isolated", "--disable-pip-version-check",
            "install", "--no-deps", "--no-index", "--target", install, wheel, env=config, cwd=folder)
        with socket.socket() as probe:
            probe.bind((HOST, 0))
            port = probe.getsockname()[1]
        server = subprocess.Popen([sys.executable, "-m", "uvicorn", "app.main:app",
                                   "--host", HOST, "--port", str(port), "--no-access-log"],
                                  env=config, cwd=install)
        try:
            deadline = time.monotonic() + 40
            while time.monotonic() < deadline and server.poll() is None:
                try:
                    if get(port, "/health/live")[0] == 200:
                        break
                except OSError:
                    pass
                time.sleep(0.2)
            else:
                raise RuntimeError("Installed API did not start")
            for path, code in (("/analytics", 404), ("/auth/client.js", 404),
                               ("/health/ready", 503), ("/health/workspace", 503)):
                if get(port, path)[0] != code:
                    raise RuntimeError(f"Unexpected installed API result for {path}")
            yield f"http://{HOST}:{port}"
        finally:
            if server.poll() is None:
                server.terminate()
                try:
                    server.wait(timeout=8)
                except subprocess.TimeoutExpired:
                    server.kill()
                    server.wait()


def verify_proxy(port, api):
    site = origin(f"http://{HOST}:{port}")
    report = workspace_report(site, origin(api))
    failed = {name for name, result in report["checks"].items() if not result["ok"]}
    if report["ok"] or failed != {"ready", "workspace"}:
        raise RuntimeError(f"Unexpected offline workspace checks: {sorted(failed)}")
    failure = read_json(origin(api), "/health/workspace", "Offline readiness", 503)
    if failure["error"]["code"] != "service_unavailable":
        raise RuntimeError("Unexpected offline readiness response")
    print("Installed API, Next.js proxies and offline readiness checks passed", flush=True)


def build_and_test(env, private):
    kind = "authenticated" if private else "public"
    print(f"Checking {kind} site", flush=True)
    with (packaged_api(env) if private else nullcontext("")) as api, staged_site(env, api) as (build, config):
        with serve(build, config) as port:
            if private:
                verify_proxy(port, api)
            run("node", API / "tests/home.cjs", env={**env, "TEST_ORIGIN": f"http://{HOST}:{port}",
                                                     "TEST_PRIVATE": "1" if private else "0"})
            if private:
                run("node", API / "tests/hiring.cjs", env={**env, "TALENTRA_TEST_PORT": str(port)})
            else:
                verify_public(port)
                run("node", API / "tests/accessibility.cjs", env={**env, "TEST_ORIGIN": f"http://{HOST}:{port}"})
                run("node", API / "tests/insights.cjs", env={**env, "TEST_ORIGIN": f"http://{HOST}:{port}"})
                run("node", API / "tests/studio.cjs", env={**env, "TEST_ORIGIN": f"http://{HOST}:{port}"})
                run("node", API / "tests/evidence.cjs", env={**env, "TEST_ORIGIN": f"http://{HOST}:{port}"})
                run("node", API / "tests/placement.cjs", env={**env, "TALENTRA_TEST_PORT": str(port)})
        if not private:
            verify_trial(build, config)
            locked = {**config, "TALENTRA_DEMO_PASSWORD": secrets.token_urlsafe(32)}
            with serve(build, locked) as port:
                run("node", API / "tests/login.cjs", env={**locked, "TALENTRA_TEST_PORT": str(port)})
    print(f"Passed {kind} build and route checks", flush=True)


def main():
    env = environment()
    if not NEXT.is_file() or not (API / "node_modules/playwright").is_dir():
        raise SystemExit("Install frontend and backend npm dependencies before running release checks.")
    run(sys.executable, "-m", "pytest", "-q", "tests", env=env)
    run(sys.executable, "-m", "pytest", "-q", "-rs", cwd=API, env=env)
    run("node", "--test", *sorted(SITE.glob("*.test.mjs")), env=env)
    run("node", "analytics-check.mjs", cwd=SITE, env=env)
    run("node", API / "tests/dictionary.cjs", env=env)
    run("node", API / "tests/progression-sql.cjs", sys.executable, env=env)
    run("node", API / "tests/gig-outcomes-sql.cjs", sys.executable, env=env)
    run("node", API / "tests/collections-sql.cjs", sys.executable, env=env)
    run("node", API / "tests/open-jobs-sql.cjs", sys.executable, env=env)
    run("node", API / "tests/directory-sql.cjs", env=env)
    for private in (False, True):
        build_and_test(env, private)
    print("Offline checks passed. Live PostgreSQL, external sign-in and deployment remain separate.")


if __name__ == "__main__":
    main()
