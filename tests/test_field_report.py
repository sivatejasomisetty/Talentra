import sys
from pathlib import Path
from unittest.mock import MagicMock

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "benchmarks"))
import field_report as f
from index_trials import CASES, indexes


def test_guarded_targets_and_rollback(monkeypatch):
    connect = MagicMock()
    monkeypatch.setattr(f.psycopg, "connect", connect)
    with pytest.raises(ValueError):
        f.connect("postgres", None)
    f.connect(f.BENCH, None)
    assert "default_transaction_read_only=on" in connect.call_args.kwargs["options"]
    c = MagicMock()
    c.info.dbname = f.BENCH
    with pytest.raises(ValueError):
        f.verify_qa(c, "assignment_revocation")
    c.execute.assert_not_called()
    c.info.dbname = f.QA
    for test in ("application_mart", "assignment_revocation", "licence_boundaries", "campus_integrity_smoke",
                 "audit_event_isolation", "gig_overlap_test", "concurrency_and_integrity",
                 "business_workflow_smoke"):
        f.verify_qa(c, test)
        assert c.execute.call_args_list[-2].args == ("ROLLBACK",)
        assert c.execute.call_args.args == ("SET default_transaction_read_only=on",)


def test_trials_and_inventory(tmp_path, monkeypatch):
    assert len(CASES) == 11
    assert indexes({"Plans": [{"Index Name": "sample"}]}) == {"sample"}
    monkeypatch.setattr(f, "OUT", tmp_path)
    c = MagicMock()
    def execute(sql):
        cur = MagicMock()
        cur.fetchone.return_value = ((False,) if "EXCEPT ALL" in sql else
                                     ([{"Execution Time": 1, "Plan": {"Actual Rows": 4}}],))
        return cur
    c.execute.side_effect = execute
    r = {"run": "sample", "plans": {}, "checks": {}}
    f.plans(c, r)
    assert len(r["plans"]) == 12
    assert len(list((tmp_path / "sample").glob("Q??.json"))) == 12
    assert r["recruiter_trial"]["same_counts"]
    assert r["plans"]["Q05"]["p95"] == 1


def test_reject_market_disagreement():
    c = MagicMock()
    c.execute.return_value.fetchone.side_effect = [
        ({"audit": {"jobs": 1, "applications": 8}},),
        ({"jobs": {"Cloud": 1}, "rows": [["Cloud", "2026-12", "direct", 5, 0, 0, 0]]},)]
    with pytest.raises(ValueError, match="Counts disagree"):
        f.market(c, {})
