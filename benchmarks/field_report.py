"""Local operator checks. No web service receives the operator password."""
import argparse
from datetime import datetime, timezone
from getpass import getpass, GetPassWarning
import json
import os
from pathlib import Path
import sys
import warnings
from uuid import UUID

import psycopg
from benchmark_runner import load_queries, percentile
from index_trials import measure
from schema_parity import check_catalog
from recruiter_trial import record_trial, standalone
from qa_contention import CAMPUS, CASES, GIG, PHONE, run_pair
from local_report import query

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "benchmark-results"
QA = "talentra_restore_qa"
BENCH = "talentra_bench"
TENANT = "10000000-0000-4000-8000-000000000101"
sys.path.insert(0, str(ROOT / "backend"))


def connect(db, password, *, port=5432):
    if db not in (QA, BENCH) or (port != 5432 and (db != QA or port != 55439)):
        raise ValueError("Unknown target")
    return psycopg.connect(host="127.0.0.1", port=port, user="postgres", dbname=db,
                           password=password, connect_timeout=6, autocommit=True,
                           options="-c default_transaction_read_only=on -c statement_timeout=300000 "
                                   "-c lock_timeout=3000 -c timezone=UTC -c max_parallel_workers_per_gather=1")


def save(report):
    OUT.mkdir(exist_ok=True)
    target = OUT / "field.json"
    tmp = target.with_suffix(".tmp")
    tmp.write_text(json.dumps(report, allow_nan=False), encoding="utf8")
    tmp.replace(target)


def account(i):
    return UUID(f"00000000-0000-4000-8000-{i:012d}")


def check_workspace(password, actor, tenant):
    from sqlalchemy import create_engine, text
    from sqlalchemy.orm import Session
    from app.api.v1.analytics import get_analytics_overview, AnalyticsOverview
    from app.api.v1.campus import overview as placement_overview
    from app.auth.principal import Principal
    from app.core.exceptions import AuthorizationError

    def driver():
        c = connect(QA, password)
        c.autocommit = False
        return c

    engine = create_engine("postgresql+psycopg://", creator=driver, hide_parameters=True)
    try:
        with Session(engine) as db:
            db.execute(text("SET LOCAL ROLE talentra_app"))
            safe = db.execute(text("""SELECT NOT rolsuper AND NOT rolbypassrls
                AND row_security_active('recruitment.application')
                FROM pg_roles WHERE rolname=current_user""")).scalar_one()
            if not safe:
                raise ValueError("Runtime privileges")
            db.execute(text("SELECT security.set_request_context(:u,:t)"),
                       {"u": account(actor), "t": account(tenant)})
            if actor == 3:
                campus = placement_overview(db)
                if (campus["tenant_id"] != account(tenant)
                        or not 0 < campus["students"] <= campus["applications"]
                        or campus["applications"] != sum(campus["stages"].values())
                        or campus["joined_students"] > campus["students"]
                        or campus["joined_students"] > campus["stages"].get("joined", 0)):
                    raise ValueError("Expected a shared demo application in the university report")
                return
            principal = Principal("local-fixture", "demo", internal_user_id=account(actor),
                                  tenant_id=account(tenant))
            try:
                data = get_analytics_overview(db, principal, account(tenant))
            except AuthorizationError:
                if actor == 7:
                    return
                raise
            if actor == 7:
                raise ValueError("Candidate received workspace analytics")
            result = AnalyticsOverview.model_validate(data)
            m = result.metrics
            if not (m.applications == sum(x.value for x in result.applications_by_status)
                    == sum(x.value for x in result.applications_by_source)
                    == sum(x.value for x in result.applications_by_month)
                    and m.unique_joined_applicants <= m.unique_applicants <= m.applications
                    and m.joined <= m.applications and m.applications > 0):
                raise ValueError("Aggregate mismatch")
    finally:
        engine.dispose()


def check(report, name, action):
    try:
        action()
        status = "pass"
    except Exception as exc:
        status = "failed " + (getattr(exc, "sqlstate", None) or
                              getattr(getattr(exc, "orig", None), "sqlstate", None) or type(exc).__name__)
    print(name, status, flush=True)
    report["checks"][name] = status
    save(report)


def verify_qa(c, name):
    sql = (ROOT / "tests" / (name + ".sql")).read_text(encoding="utf8")
    if name == "business_workflow_smoke":
        sql = "BEGIN READ ONLY;\n" + sql.split(r"\echo")[0] + "\nROLLBACK;"
    if not sql.strip().endswith("ROLLBACK;") or "COMMIT;" in sql.upper():
        raise ValueError("Expected rollback fixture")
    if c.info.dbname != QA:
        raise ValueError("Unexpected target")
    c.execute("SET default_transaction_read_only=off")
    try:
        c.execute(sql, prepare=False)
    finally:
        c.execute("ROLLBACK")
        c.execute("SET default_transaction_read_only=on")


MARKET = """
WITH jobs AS MATERIALIZED (
 SELECT id,tenant_id, CASE title
 WHEN 'Graduate Software Engineer' THEN 'Software'
 WHEN 'Frontend Engineer' THEN 'Frontend'
 WHEN 'Data Analyst' THEN 'Data'
 WHEN 'Cloud Support Associate' THEN 'Cloud'
 WHEN 'Operations Specialist' THEN 'Operations'
 ELSE 'Other' END AS family
 FROM recruitment.job_requirement WHERE tenant_id=%s AND public_id LIKE 'SCALE-JOB-%%'
), grouped AS (
 SELECT j.family, to_char(a.submitted_at,'YYYY-MM') AS month,
 split_part(a.application_source_key,'.',2) AS source,
 count(*) AS applications,
 count(*) FILTER (WHERE a.application_status_key='application_status.joined') AS joined,
 count(*) FILTER (WHERE a.application_status_key='application_status.applied') AS applied,
 count(*) FILTER (WHERE a.application_status_key='application_status.rejected') AS rejected
 FROM jobs j JOIN recruitment.application a ON (j.id,j.tenant_id)=(a.job_requirement_id,a.tenant_id)
 GROUP BY 1,2,3
)
SELECT json_build_object('jobs',(SELECT json_object_agg(family,n) FROM
 (SELECT family,count(*) n FROM jobs GROUP BY family) j),
 'rows',json_agg(json_build_array(family,month,source,applications,joined,applied,rejected)
 ORDER BY family,month,source)) FROM grouped
"""


def scale_gate(report):
    expected = {"profiles": 1000000, "jobs": 100000, "applications": 5000000,
                "applicants": 1000000, "broken": 0, "missing": 0, "unassigned": 0}
    if any(report["audit"][k] != n for k, n in expected.items()) or report["grants"] != 1000:
        raise ValueError("Scale target or integrity check incomplete")


def market(c, report):
    with c.transaction():
        c.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
        audit = c.execute(query("audit")).fetchone()[0]
        data = c.execute(MARKET, (TENANT,)).fetchone()[0]
        if (sum(data["jobs"].values()) != audit["audit"]["jobs"] or
                sum(r[3] for r in data["rows"]) != audit["audit"]["applications"]):
            raise ValueError("Counts disagree")
        report.update(market=data, audit=audit["audit"], bytes=audit["bytes"],
                      captured=audit["checked"])
        report["grants"] = c.execute("""
          SELECT count(DISTINCT application_id)
          FROM generate_series(1,1000) g
          JOIN recruitment.application_visibility_grant v
            ON v.application_id=md5('talentra-scale-application-' || g)::uuid
          WHERE tenant_id='10000000-0000-4000-8000-000000000102'
            AND purpose_key='grant_purpose.placement_support'
            AND granted_by='10000000-0000-4000-8000-000000000005'
            AND revoked_at IS NULL AND (expires_at IS NULL OR expires_at>now())
        """).fetchone()[0]
        report["storage"] = c.execute("""
          SELECT json_object_agg(relname,json_build_object(
              'table_bytes', pg_table_size(relname::regclass),
              'index_bytes', pg_indexes_size(relname::regclass)))
          FROM unnest(ARRAY['profile.candidate_profile','recruitment.job_requirement',
            'recruitment.application','recruitment.application_status_event',
            'communication.notification_delivery']) AS t(relname)
        """).fetchone()[0]
        print("Applications", audit["audit"]["applications"], flush=True)


def plans(c, report):
    out = OUT / report["run"]
    out.mkdir(exist_ok=True)
    for label, sql in load_queries(ROOT / "benchmarks/benchmark_queries.sql"):
        key = label[:3]
        print("Measuring", key, flush=True)
        with c.transaction():
            c.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
            stmt = sql.replace("EXPLAIN (ANALYZE,BUFFERS)", "EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON)")
            if not stmt.startswith("EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON)"):
                raise ValueError("Unexpected query")
            if key == "Q05":
                print("Comparing all recruiter job counts", flush=True)
                # A failed alternative rolls back to a savepoint. Keep the
                # original plan and the remaining benchmarks available.
                def trial():
                    with c.transaction():
                        result = record_trial(c, sql, out, OUT)
                    report["recruiter_trial"] = result
                    report["plans"][key] = dict(rows=result["rows"], **result["baseline"])
                check(report, "Recruiter comparison", trial)
                if report["checks"]["Recruiter comparison"] == "pass":
                    continue
            baseline = c.execute(stmt).fetchone()[0][0]
            (out / (key + ".json")).write_text(json.dumps(baseline), encoding="utf8")
            timings = [c.execute(stmt).fetchone()[0][0]["Execution Time"] for _ in range(5)]
            report["plans"][key] = dict(rows=baseline["Plan"]["Actual Rows"], samples=timings,
                                        **{f"p{p}": percentile(timings,p) for p in (50,95,99)})
        save(report)


def check_version(demo):
    if demo.info.dbname != QA:
        raise ValueError("Expected disposable QA database")
    versions = [v for v, in demo.execute("SELECT version FROM public.tal_schema_migration ORDER BY version")]
    if len(versions) not in range(26, 32) or versions != [f"V{i:03}" for i in range(1, len(versions)+1)]:
        raise ValueError("Expected contiguous migrations from V001 ending at V026 through V031")
    return versions[-1]


def hiring_workflow(password, *, port=5432):
    from qa_hiring import verify_hiring
    verify_hiring(lambda: connect(QA, password, port=port), port=port)


def rollback_checks(demo, password, version, run, *, port=5432):
    scripts = ["application_mart", "assignment_revocation", "licence_boundaries", "campus_integrity_smoke",
               "audit_event_isolation", "gig_overlap_test", "concurrency_and_integrity", "business_workflow_smoke"]
    pairs = list(CASES)
    if version >= "V027":
        scripts.append("campus_sharing")
        pairs.append(CAMPUS)
    if version >= "V029":
        scripts.append("gig_decisions")
        pairs.append(GIG)
    if version >= "V030":
        scripts.append("private_phone")
        pairs.append(PHONE)
    if version >= "V031":
        scripts.append("workspace_directory")
    if version >= "V030":
        run("Website schema parity", lambda: check_catalog(demo, version))
    run("Hiring lifecycle", lambda: hiring_workflow(password, port=port))
    for test in scripts:
        run(test, lambda test=test: verify_qa(demo, test))
    with connect(QA, password, port=port) as other:
        for case in pairs:
            run(case, lambda case=case: run_pair(demo, other, case, port=port))


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--recruiter-only", action="store_true",
                      help="Compare Q05 plans on talentra_bench read-only, without QA or other benchmarks")
    mode.add_argument("--qa-only", action="store_true",
                      help="Run role, SQL and two-session rollback checks without opening the benchmark")
    mode.add_argument("--workflows-only", action="store_true",
                        help="Check V026-compatible role workflows with rollback on talentra_restore_qa only")
    parser.add_argument("--qa-port", type=int, choices=(5432, 55439),
                        help="Explicit loopback port for --qa-only. Defaults to 5432.")
    args = parser.parse_args(argv)
    if args.qa_port is not None and not args.qa_only:
        parser.error("--qa-port requires --qa-only")
    for key in list(os.environ):
        if key.startswith("PG"):
            del os.environ[key]
    warnings.simplefilter("error", GetPassWarning)
    password = getpass("Local PostgreSQL password (hidden): ")
    if args.recruiter_only:
        original, = [sql for label, sql in load_queries(ROOT / "benchmarks/benchmark_queries.sql")
                     if label.startswith("Q05:")]
        with connect(BENCH, password) as c:
            print("Checking all recruiter counts on talentra_bench read-only", flush=True)
            standalone(c, original, OUT)
        return
    if args.qa_only:
        def run(name, action):
            print("Testing", name, flush=True)
            action()
        port = args.qa_port or 5432
        with connect(QA, password, port=port) as demo:
            version = check_version(demo)
            print("Checking talentra_restore_qa", version, "on port", port, flush=True)
            rollback_checks(demo, password, version, run, port=port)
        print("QA rollback checks passed for", version)
        return
    if args.workflows_only:
        with connect(QA, password) as demo:
            check_version(demo)
        print("Testing talentra_restore_qa under talentra_app with rollback", flush=True)
        hiring_workflow(password)
        print("Hiring, sourcing, gigs, billing, runtime checks and rollback passed.")
        return
    with connect(BENCH, password) as c:
        report = dict(run=datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ"),
                      version=c.info.server_version, checks={}, plans={}, cpus=os.cpu_count())
        print("Connected to talentra_bench read-only", flush=True)
        for actor, tenant, name in [(4,102,"Employer"),(5,102,"Recruiter"),(3,101,"Placement"),
                                     (7,102,"Candidate denial")]:
            check(report, name, lambda: check_workspace(password, actor, tenant))

        def qa():
            with connect(QA, password) as demo:
                version = check_version(demo)
                rollback_checks(demo, password, version, lambda name, action: check(report, name, action))
                def modules():
                    sql = (ROOT / "benchmarks/module_evidence.sql").read_text(encoding="utf8")
                    stats = demo.execute(sql).fetchone()[0]
                    report["modules"] = stats
                    if stats["Capacity breaches"] or stats["Overallocated licences"]:
                        raise ValueError("Fixture capacity breached")
                check(report, "Module counts", modules)
                check(report, "Index comparisons", lambda: measure(demo, report))

        check(report, "QA schema", qa)
        check(report, "Benchmark reconciliation", lambda: market(c, report))
        if report["checks"]["Benchmark reconciliation"] == "pass":
            check(report, "Scale target and grants", lambda: scale_gate(report))
        check(report, "Query plans", lambda: plans(c, report))
        if any(s != "pass" for s in report["checks"].values()):
            sys.exit("Some checks failed. See benchmark-results/field.json.")
        print("Checks complete.")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        code = getattr(error, "sqlstate", None) or getattr(getattr(error, "orig", None), "sqlstate", None)
        sys.exit("Local check stopped with " + (code or type(error).__name__))
