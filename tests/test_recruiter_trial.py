from datetime import datetime, timezone
import json
from pathlib import Path
import sqlite3
import sys
from unittest.mock import MagicMock

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "benchmarks"))
import field_report as report
import recruiter_trial as trial

ORIGINAL = report.load_queries(report.ROOT / "benchmarks/benchmark_queries.sql")[4][1]


def connection(mismatch=False, mode="on", jobs=55):
    c = MagicMock()
    order = []

    def execute(sql):
        cur = MagicMock()
        if "current_database()" in sql:
            cur.fetchone.return_value = ("talentra_bench", "postgres", mode, "repeatable read",
                                         datetime(2026, 12, 28, tzinfo=timezone.utc))
        elif "EXCEPT ALL" in sql:
            assert sql.count("EXCEPT ALL") == 2 and "LIMIT 50" not in sql
            cur.fetchone.return_value = (mismatch, jobs, 210)
        elif sql.startswith("EXPLAIN"):
            alt = "WITH volumes" in sql
            order.append("B" if alt else "A")
            cur.fetchone.return_value = ([{
                "Execution Time": 15 if alt else 20,
                "Plan": {"Actual Rows": min(50, jobs), "Shared Hit Blocks": 12,
                         "Shared Read Blocks": 4, "Temp Read Blocks": 1,
                         "Temp Written Blocks": 2, "Plans": [{"Shared Hit Blocks": 9}],
                         "Filter": "private plan detail"},
            }],)
        else:
            assert "REPEATABLE READ, READ ONLY" in sql
        return cur

    c.execute.side_effect = execute
    return c, order


def test_only_local_benchmark_and_no_private_plan_data_in_summary(tmp_path, monkeypatch):
    c, order = connection()
    connect = MagicMock()
    connect.return_value.__enter__.return_value = c
    monkeypatch.setattr(report, "connect", connect)
    monkeypatch.setattr(report, "getpass", lambda _: None)
    monkeypatch.setattr(report, "OUT", tmp_path)
    monkeypatch.setattr(report.os, "environ", {})
    report.main(["--recruiter-only"])
    connect.assert_called_once_with(report.BENCH, None)
    assert "".join(order) == "AB" + "ABBAABBAAB"
    assert not (tmp_path / "field.json").exists()
    text = (tmp_path / "recruiter.json").read_text()
    assert "private plan detail" not in text
    result = json.loads(text)["trial"]
    assert result["same_counts"] and result["jobs"] == 55
    assert result["candidate"]["buffers"]["hits"] == 12
    assert result["baseline"]["p95"] == 20
    assert result["candidate"]["p99"] == 15


@pytest.mark.parametrize("kwargs", [{"mismatch": True}, {"mode": "off"}, {"jobs": 0}])
def test_no_statement_timing_if_comparison_unreliable(tmp_path, kwargs):
    c, order = connection(**kwargs)
    path = tmp_path / "recruiter.json"
    path.write_text('{"status": "pass"}')
    with pytest.raises(ValueError):
        trial.standalone(c, ORIGINAL, tmp_path)
    assert not order and json.loads(path.read_text()) == {"status": "failed", "trial": None}


def test_failed_alternative_preserves_all_twelve_baselines(tmp_path, monkeypatch):
    c, order = connection(mismatch=True)
    monkeypatch.setattr(report, "OUT", tmp_path)
    result = dict(run="example", plans={}, checks={})
    report.plans(c, result)
    assert len(result["plans"]) == 12
    assert result["checks"]["Recruiter comparison"] == "failed ValueError"
    assert "recruiter_trial" not in result
    assert result["plans"]["Q05"]["p95"] == 20
    assert (tmp_path / "example/Q12.json").is_file()
    assert "B" not in order


def test_count_queries_with_inline_assignments():
    # Pure relational check against in-memory VALUES. Strip only the PG cast
    # and schema qualifier. The actual PostgreSQL plans and RLS require a live run.
    actor = "10000000-0000-4000-8000-000000000002"
    fixture = f"""
    WITH job_team_member(job_requirement_id,tenant_id,user_account_id,revoked_at) AS (VALUES
      (1,10,'{actor}',NULL),(1,10,'{actor}','past'),(2,10,'{actor}',NULL),
      (3,11,'{actor}','past'),(4,11,'other',NULL),(5,11,'{actor}',NULL)),
    job_requirement(id,tenant_id,title) AS (VALUES
      (1,10,'same'),(2,10,'empty'),(3,11,'revoked'),(4,11,'other'),(5,11,'same')),
    application(id,tenant_id,job_requirement_id) AS (VALUES
      (11,10,1),(12,10,1),(13,11,3),(14,11,4),(15,11,5))
    SELECT * FROM (
    """
    with sqlite3.connect(":memory:") as db:
        for statement in trial.statements(ORIGINAL).values():
            query = statement.removesuffix(";").replace("recruitment.", "").replace("::uuid", "")
            assert db.execute(fixture + query + ")").fetchall() == [
                (1, "same", 2), (5, "same", 1), (2, "empty", 0)
            ]
