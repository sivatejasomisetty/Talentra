"""One local login for the partial benchmark capture and optional timing run."""
import argparse
from getpass import getpass
import json
import os
from pathlib import Path
import sys
import warnings

import psycopg
from getpass import GetPassWarning
from benchmark_runner import load_queries, percentile, run_one

HERE = Path(__file__).resolve().parent


def query(name):
    source = (HERE / f"capture_{name}.sql").read_text(encoding="utf-8")
    sql = source.split("BEGIN READ ONLY;", 1)[1].split(r"\gset", 1)[0]
    return sql[sql.index("WITH "):].strip()


def write(name, data):
    dest = HERE / f"local-{name}.json"
    tmp = dest.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, allow_nan=False), encoding="utf-8")
    tmp.replace(dest)
    print("Saved", dest.name, flush=True)


def collect(conn, runs):
    with conn.transaction():
        conn.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
        conn.execute("SET LOCAL TIME ZONE 'UTC'")
        conn.execute("SET LOCAL max_parallel_workers_per_gather = 1")
        pulse = conn.execute(query("pulse")).fetchone()[0]
        if sum(cell[3] for cell in pulse["cells"]) != pulse["total"]:
            raise ValueError("Submission totals disagree")
        write("pulse", pulse)
        print("Applications:", pulse["total"], "Jobs:", pulse["jobs"], flush=True)
        audit = conn.execute(query("audit")).fetchone()[0]
        write("audit", audit)
        if audit["audit"]["applications"] != pulse["total"] or audit["audit"]["jobs"] != pulse["jobs"]:
            raise ValueError("Audit and report cover different job or application populations")
    if not runs:
        return
    results = {"snapshot": pulse["at"], "server_version": conn.info.server_version,
               "runs": runs, "warmups": 1, "queries": []}
    for label, sql in load_queries(HERE / "benchmark_queries.sql"):
        print("Timing", label[:3], flush=True)
        run_one(conn, sql)
        values = [run_one(conn, sql)[0] for _ in range(runs)]
        row = {"label": label, "execution_ms": values}
        row.update({f"p{p}": round(percentile(values, p), 3) for p in (50, 95, 99)})
        results["queries"].append(row)
        write("timings", results)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runs", type=int, default=0)
    parser.add_argument("--passfile", action="store_true")
    parser.add_argument("--qa", action="store_true", help="Create fresh local talentra_restore_qa and run demo tests")
    args = parser.parse_args()
    if args.runs and not 5 <= args.runs <= 100:
        parser.error("Use 5 to 100 measured runs or leave out --runs")
    for key in list(os.environ):
        if key.startswith("PG") and key != "PGPASSFILE":
            del os.environ[key]
    warnings.simplefilter("error", GetPassWarning)
    password = None if args.passfile else getpass("Local PostgreSQL password (hidden): ")
    with psycopg.connect(host="127.0.0.1", port=5432, user="postgres", dbname="talentra_bench",
                         password=password, autocommit=True, connect_timeout=8,
                         options="-c default_transaction_read_only=on -c statement_timeout=900000 -c lock_timeout=2000") as conn:
        if conn.execute("SHOW transaction_read_only").fetchone()[0] != "on":
            raise ValueError("Expected read-only access")
        if args.qa:
            from qa_local import qa
            try:
                qa(password, write)
            except (OSError, ValueError, psycopg.Error):
                print("QA interrupted. Check local-qa.json. Continuing benchmark capture.")
        del password
        collect(conn, args.runs)


if __name__ == "__main__":
    try:
        main()
    except psycopg.Error as error:
        sys.exit(f"PostgreSQL check failed ({error.sqlstate or 'connection'}). Check local access or query timeout.")
    except GetPassWarning:
        sys.exit("Use a local interactive terminal with hidden password input.")
