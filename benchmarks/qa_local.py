"""One-shot local QA. No cluster role creation or membership changes."""
import os
from pathlib import Path
import re
import subprocess

import psycopg

ROOT = Path(__file__).resolve().parents[1]
TARGET = "talentra_restore_qa"
BIN = Path("D:/Downloads/postgres/bin")
BASH = Path("C:/Program Files/Git/bin/bash.exe")


def qa(password, save):
    files = sorted((ROOT / "migrations").glob("V*.sql"))
    if [f.name.split("__")[0] for f in files if f.name.split('__')[0] <= 'V026'] != [f"V{i:03}" for i in range(1, 27)]:
        raise ValueError("Expected V001 through V026 only.")
    if not BASH.exists() or not (BIN/"psql.exe").exists():
        raise ValueError("Git Bash or local PostgreSQL tools missing.")
    env = {k: v for k, v in os.environ.items() if not k.startswith("PG") and k not in
           ("BASH_ENV", "ENV", "SHELLOPTS", "BASHOPTS")}
    env.update(PGHOST="127.0.0.1", PGPORT="5432", PGUSER="postgres", PGDATABASE=TARGET,
               DATABASE_URL=TARGET, PATH=str(BIN)+os.pathsep+env["PATH"])
    if password:
        env["PGPASSWORD"] = password
    report = {"database": TARGET, "steps": {}}

    def step(name, command, sql=None):
        result = subprocess.run(command, cwd=ROOT, env=env, input=sql, capture_output=True)
        errors = result.stderr.decode(errors="replace")
        detail = re.search(r"(?:ERROR|FATAL):\s+(?:[A-Z0-9]{5}: )?([^\n]+)", errors)
        status = "executed" if not result.returncode else "failed"
        if result.returncode and detail:
            # Only a short allowlisted class of diagnostic is recorded.
            for kind in ("permission denied", "does not exist", "syntax error",
                         "duplicate key", "violates", "already exists"):
                if kind in detail[1]:
                    status += " - " + kind
                    break
        report["steps"][name] = status
        save("qa", report)
        return result.returncode == 0

    psql = [str(BIN/"psql.exe"), "-X", "-w", "-v", "ON_ERROR_STOP=1", "-d", TARGET]
    if not step("create", [str(BIN/"createdb.exe"), "-w", "--maintenance-db=postgres",
                           "-T", "template0", TARGET]):
        return
    if not step("migrations", [str(BASH), "--noprofile", "--norc", "scripts/apply_migrations.sh", "--through", "V026"]):
        return
    if not step("demo", psql+["-f","seed/demo_seed.sql"]):
        return
    step("functional", psql+["-f","tests/functional_smoke.sql"])
    with psycopg.connect(host="127.0.0.1", port=5432, dbname=TARGET, user="postgres",
                          password=password, connect_timeout=8) as conn:
        role = conn.execute("SELECT 1 FROM pg_roles WHERE rolname='talentra_app' "
                            "AND NOT rolsuper AND NOT rolbypassrls").fetchone()
        report["versions"] = conn.execute("SELECT count(*) FROM public.tal_schema_migration").fetchone()[0]
    if not role:
        report["steps"]["role_tests"] = "skipped - restricted talentra_app unavailable"
        step("mart_refresh", psql+["-c", "BEGIN ISOLATION LEVEL REPEATABLE READ; "
             "SELECT analytics.refresh_application_mart('00000000-0000-4000-8000-000000000102'); ROLLBACK;"])
        return
    # The complete role script creates a login and grants cluster membership.
    # Use only its database-specific privileges inside this approved target.
    grants = (ROOT/"scripts/create_app_role.sql").read_text(encoding="utf-8")
    grants = grants[grants.index("DO $$ BEGIN EXECUTE format"):grants.index("-- Permit the database owner")]
    if re.search(r"(?i)\b(?:CREATE|ALTER|DROP)\s+ROLE\b|GRANT\s+talentra_app\s+TO", grants):
        raise ValueError("Unexpected global role change.")
    if not step("local_grants", psql+["-1","-f","-"], grants.encode()):
        return
    for test in ("application_mart", "business_workflow_smoke", "rls_isolation",
                 "concurrency_and_integrity", "gig_overlap_test", "campus_integrity_smoke",
                 "audit_event_isolation"):
        step(test, psql+["-f",f"tests/{test}.sql"])
