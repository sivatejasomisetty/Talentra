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
                 "campus_sharing", "audit_event_isolation", "gig_overlap_test", "concurrency_and_integrity",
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


def test_quick_workflow_never_connects_to_benchmark_or_replaces_the_report(monkeypatch):
    connect = MagicMock()
    demo = connect.return_value.__enter__.return_value
    demo.info.dbname = f.QA
    demo.execute.return_value = [(f"V{i:03}",) for i in range(1, 27)]
    run, save = MagicMock(), MagicMock()
    monkeypatch.setattr(f, "connect", connect)
    monkeypatch.setattr(f, "getpass", lambda _: None)
    monkeypatch.setattr(f, "hiring_workflow", run)
    monkeypatch.setattr(f, "save", save)
    monkeypatch.setattr(f.os, "environ", {})
    f.main(["--workflows-only"])
    connect.assert_called_once_with(f.QA, None)
    run.assert_called_once_with(None)
    save.assert_not_called()
    demo.execute.return_value[-1] = ("V027",)
    with pytest.raises(ValueError):
        f.main(["--workflows-only"])
    run.assert_called_once_with(None)
    save.assert_not_called()


def test_placement_script_requires_ordered_schema():
    demo = MagicMock()
    demo.info.dbname = f.QA
    demo.execute.return_value = [(f"V{i:03}",) for i in range(1, 28)]
    assert f.check_version(demo) == "V027"
    demo.execute.return_value.append(("V028",))
    assert f.check_version(demo) == "V028"
    demo.execute.return_value.append(("V029",))
    with pytest.raises(ValueError):
        f.check_version(demo)
