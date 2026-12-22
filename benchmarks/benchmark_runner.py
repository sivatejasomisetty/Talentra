#!/usr/bin/env python3
"""Run the 12 read-only EXPLAIN ANALYZE cases repeatedly and report p50/p95/p99.

Install: python -m pip install -r requirements-benchmark.txt
Run:    DATABASE_URL='postgresql://...' python benchmarks/benchmark_runner.py --runs 10

Connect as the database owner for raw physical-query benchmarks. Run the separate RLS
suite using talentra_app. This script stores EXPLAIN text plans and does not change data.
"""
from __future__ import annotations

import argparse
import os
import re
import json
import sys
from pathlib import Path

try:
    import psycopg
except ImportError:
    print("Missing dependency: install with `python -m pip install -r requirements-benchmark.txt`", file=sys.stderr)
    raise SystemExit(2)

PLAN_RE = re.compile(r"Execution Time:\s*([0-9]+(?:\.[0-9]+)?)\s*ms", re.IGNORECASE)
QUERY_RE = re.compile(r"(?=^-- Q\d{2}:)", re.MULTILINE)


def percentile(values: list[float], p: float) -> float:
    """Linear interpolation percentile, where p is 0..100."""
    ordered = sorted(values)
    if not ordered:
        raise ValueError("No timing samples")
    if len(ordered) == 1:
        return ordered[0]
    position = (len(ordered) - 1) * p / 100.0
    lo = int(position)
    hi = min(lo + 1, len(ordered) - 1)
    fraction = position - lo
    return ordered[lo] * (1.0 - fraction) + ordered[hi] * fraction


def load_queries(path: Path) -> list[tuple[str, str]]:
    source = path.read_text(encoding="utf-8")
    chunks = QUERY_RE.split(source)
    queries: list[tuple[str, str]] = []
    for chunk in chunks:
        chunk = chunk.strip()
        if not chunk:
            continue
        lines = chunk.splitlines()
        label = lines[0].removeprefix("-- ").strip()
        sql_lines = [line for line in lines[1:] if not line.lstrip().startswith("--")]
        sql = "\n".join(sql_lines).strip()
        if sql:
            queries.append((label, sql))
    if len(queries) != 12:
        raise RuntimeError(f"Expected 12 benchmark queries, found {len(queries)}")
    return queries


def run_one(conn: psycopg.Connection, sql: str) -> tuple[float, str]:
    with conn.cursor() as cur:
        cur.execute(sql)
        rows = cur.fetchall()
    plan = "\n".join(str(row[0]) for row in rows)
    match = PLAN_RE.search(plan)
    if not match:
        raise RuntimeError("Could not parse Execution Time from EXPLAIN output:\n" + plan)
    return float(match.group(1)), plan


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runs", type=int, default=10, help="measured runs per query after one warm-up (default: 10)")
    parser.add_argument("--query-file", default="benchmarks/benchmark_queries.sql")
    parser.add_argument("--output-dir", default="benchmark-results")
    parser.add_argument("--check", action="store_true", help="Check the query inventory offline")
    args = parser.parse_args()
    if args.runs < 5:
        parser.error("Use at least 5 measured runs to report percentiles")
    queries = load_queries(Path(args.query_file))
    for index, (label, sql) in enumerate(queries, start=1):
        if not label.startswith(f"Q{index:02d}:"):
            parser.error(f"Unexpected query order at position {index}")
        if not re.match(r"EXPLAIN\s*\(\s*ANALYZE\s*,\s*BUFFERS\s*\)\s+SELECT\b", sql, re.I):
            parser.error(f"Unexpected EXPLAIN format for Q{index:02d}")
    if args.check:
        print(f"Checked {len(queries)} ordered EXPLAIN cases offline. No SQL executed.")
        return 0
    dsn = os.environ.get("DATABASE_URL")
    if not dsn:
        parser.error("Set DATABASE_URL to the isolated benchmark database connection string")

    output = Path(args.output_dir)
    output.mkdir(parents=True, exist_ok=True)
    summary: list[str] = ["# Talentra benchmark results", "", f"Measured runs per query: {args.runs}", "", "| Query | p50 ms | p95 ms | p99 ms |", "|---|---:|---:|---:|"]

    with psycopg.connect(dsn, autocommit=True, connect_timeout=15, options="-c default_transaction_read_only=on") as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT version(), current_database(), current_user, now()")
            version, database, user, started = cur.fetchone()
        (output / "environment.txt").write_text(
            f"started_at={started}\ndatabase={database}\nuser={user}\nversion={version}\n",
            encoding="utf-8",
        )
        for index, (label, sql) in enumerate(queries, start=1):
            # One unmeasured warm-up; the following plans are measured and saved.
            run_one(conn, sql)
            samples: list[float] = []
            last_plan = ""
            for _ in range(args.runs):
                elapsed, last_plan = run_one(conn, sql)
                samples.append(elapsed)
            qid = f"Q{index:02d}"
            (output / f"{qid}_samples.json").write_text(
                json.dumps({"query": label, "warmups": 1, "execution_ms": samples}, indent=2),
                encoding="utf-8",
            )
            (output / f"{qid}_plan.txt").write_text(last_plan + "\n", encoding="utf-8")
            summary.append(
                f"| {qid} — {label} | {percentile(samples,50):.3f} | {percentile(samples,95):.3f} | {percentile(samples,99):.3f} |"
            )
            print(summary[-1])

    summary += ["", "These values are PostgreSQL EXPLAIN execution times, not client/network round-trip latency.", "Keep the plan files and record machine/compute/cache conditions in docs/benchmark_methodology.md."]
    (output / "summary.md").write_text("\n".join(summary) + "\n", encoding="utf-8")
    print(f"\nSaved benchmark evidence to: {output.resolve()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
