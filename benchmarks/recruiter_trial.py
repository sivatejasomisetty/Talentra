"""Paired, owner-only read benchmark for the Q05 recruiter-count experiment."""
from datetime import datetime, timezone
import json
from math import isfinite
from pathlib import Path

from benchmark_runner import percentile

SAMPLES = 5
PREFIX = "EXPLAIN (ANALYZE,BUFFERS)"
EXPLAIN = "EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON) "
SUFFIX = "ORDER BY applications DESC LIMIT 50;"
COUNTERS = {
    "hits": "Shared Hit Blocks",
    "reads": "Shared Read Blocks",
    "temp_reads": "Temp Read Blocks",
    "temp_writes": "Temp Written Blocks",
}


def statements(original):
    alternative = Path(__file__).with_name("recruiter_counts.sql").read_text(encoding="utf8").strip()
    if not original.startswith(PREFIX) or not all(q.endswith(SUFFIX) for q in (original, alternative)):
        raise ValueError("Q05 shape changed")
    return {"baseline": original.removeprefix(PREFIX).strip(), "candidate": alternative}


def parity_sql(queries):
    # Compare the entire multiset. Equal counts at rank 50 allow different top
    # pages, and a limited comparison could miss changes below the cutoff.
    old, new = [queries[name].removesuffix(SUFFIX) for name in ("baseline", "candidate")]
    return f"""
        WITH baseline AS ({old}), revised AS ({new})
        SELECT EXISTS (
          (SELECT * FROM baseline EXCEPT ALL SELECT * FROM revised)
          UNION ALL
          (SELECT * FROM revised EXCEPT ALL SELECT * FROM baseline)
        ), count(*), coalesce(sum(applications),0)::bigint
        FROM baseline
    """


def observe(c, sql, rows, path=None):
    plan = c.execute(EXPLAIN + sql).fetchone()[0][0]
    root = plan["Plan"]
    ms = plan["Execution Time"]
    if root["Actual Rows"] != rows or not isfinite(ms) or ms < 0:
        raise ValueError("Q05 plan results disagree")
    if path:
        path.write_text(json.dumps(plan, allow_nan=False), encoding="utf8")
    # The top node already includes its descendants. Summing nodes double counts.
    counters = {label: root[key] for label, key in COUNTERS.items()}
    if not all(type(n) is int and n >= 0 for n in counters.values()):
        raise ValueError("Invalid buffer counter")
    return dict(ms=ms, **counters)


def summarize(results):
    samples = [row["ms"] for row in results]
    return dict(samples=samples,
                **{f"p{p}": percentile(samples, p) for p in (50, 95, 99)},
                buffers={k: percentile([row[k] for row in results], 50) for k in COUNTERS})


def compare_recruiter(c, original, out):
    # The caller starts a single repeatable-read transaction before this check.
    db, actor, mode, isolation, at = c.execute("""
        SELECT current_database(), current_user, current_setting('transaction_read_only'),
               current_setting('transaction_isolation'), transaction_timestamp()
    """).fetchone()
    if (db, actor, mode, isolation) != ("talentra_bench", "postgres", "on", "repeatable read"):
        raise ValueError("Expected a read-only local benchmark snapshot")
    queries = statements(original)
    mismatch, jobs, applications = c.execute(parity_sql(queries)).fetchone()
    if mismatch is not False:
        raise ValueError("Q05 results disagree")
    if not jobs or not applications:
        raise ValueError("Q05 requires nonempty recruiter assignments and applications")
    rows = min(50, jobs)
    for name, sql in queries.items():
        observe(c, sql, rows, out / ("Q05.json" if name == "baseline" else "Q05-candidate.json"))
    results = {name: [] for name in queries}
    for i in range(SAMPLES):
        print(f"Q05 paired run {i+1} of {SAMPLES}", flush=True)
        for name in (list(queries) if i % 2 == 0 else list(reversed(queries))):
            results[name].append(observe(c, queries[name], rows))
    return dict(kind="recruiter-paired-v1", captured=at.astimezone(timezone.utc).isoformat(),
                same_counts=True, jobs=jobs, applications=applications, rows=rows,
                **{name: summarize(values) for name, values in results.items()})


def publish(folder, status, result=None):
    folder.mkdir(exist_ok=True)
    path = folder / "recruiter.json"
    temp = path.with_suffix(".tmp")
    temp.write_text(json.dumps({"status": status, "trial": result}, allow_nan=False), encoding="utf8")
    temp.replace(path)


def record_trial(c, original, out, folder):
    # A failed refresh must never be mistaken for a fresh successful measurement.
    publish(folder, "running")
    try:
        result = compare_recruiter(c, original, out)
        publish(folder, "pass", result)
    except (Exception, KeyboardInterrupt):
        publish(folder, "failed")
        raise
    return result


def standalone(c, original, folder):
    out = folder / datetime.now(timezone.utc).strftime("Q05-%Y%m%dT%H%M%S%fZ")
    out.mkdir(parents=True)
    with c.transaction():
        c.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
        result = record_trial(c, original, out, folder)
    print("Matched", result["jobs"], "assigned jobs and", result["applications"], "applications.")
    for name in ("baseline", "candidate"):
        values = result[name]
        print(name, "p50/p95/p99 ms", *(round(values[k], 3) for k in ("p50", "p95", "p99")))
