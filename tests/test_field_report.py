import sys
from datetime import datetime, timezone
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
                 "campus_sharing", "audit_event_isolation", "gig_overlap_test", "gig_decisions", "private_phone", "concurrency_and_integrity",
                 "workspace_directory", "business_workflow_smoke"):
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
        if "current_database()" in sql:
            cur.fetchone.return_value = (f.BENCH, "postgres", "on", "repeatable read", datetime.now(timezone.utc))
        elif "EXCEPT ALL" in sql:
            cur.fetchone.return_value = (False, 4, 19)
        else:
            cur.fetchone.return_value = ([{"Execution Time": 1, "Plan": {
                "Actual Rows": 4, "Shared Hit Blocks": 5, "Shared Read Blocks": 1,
                "Temp Read Blocks": 0, "Temp Written Blocks": 0}}],)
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
    assert f.check_version(demo) == "V029"
    demo.execute.return_value.append(("V030",))
    assert f.check_version(demo) == "V030"
    demo.execute.return_value.append(("V031",))
    assert f.check_version(demo) == "V031"
    demo.execute.return_value.append(("V032",))
    with pytest.raises(ValueError):
        f.check_version(demo)


@pytest.mark.parametrize("version", [26, 27, 28, 29, 30, 31])
def test_qa_only_runs_compatible_checks_without_benchmark_or_export(monkeypatch, version):
    calls = {}
    for key in ("connect", "getpass", "hiring_workflow", "save", "verify_qa", "run_pair", "check_catalog"):
        calls[key] = MagicMock()
        monkeypatch.setattr(f, key, calls[key])
    monkeypatch.setattr(f.os, "environ", {})
    demo = calls["connect"].return_value.__enter__.return_value
    demo.info.dbname = f.QA
    demo.execute.return_value = [(f"V{i:03}",) for i in range(1, version + 1)]
    f.main(["--qa-only"])
    assert [c.args[0] for c in calls["connect"].call_args_list] == [f.QA, f.QA]
    calls["save"].assert_not_called()
    calls["hiring_workflow"].assert_called_once()
    assert calls["check_catalog"].call_count == int(version >= 30)
    scripts = {c.args[1] for c in calls["verify_qa"].call_args_list}
    pairs = {c.args[2] for c in calls["run_pair"].call_args_list}
    assert f.CASES.keys() <= pairs
    assert ("campus_sharing" in scripts) == (f.CAMPUS in pairs) == (version >= 27)
    assert ("gig_decisions" in scripts) == (f.GIG in pairs) == (version >= 29)
    assert ("private_phone" in scripts) == (f.PHONE in pairs) == (version >= 30)
    assert ("workspace_directory" in scripts) == (version >= 31)


def test_isolated_port_cannot_redirect_benchmark_or_mixed_run(monkeypatch):
    dial = MagicMock()
    monkeypatch.setattr(f.psycopg, "connect", dial)
    monkeypatch.setattr(f, "getpass", lambda _: pytest.fail("Unexpected prompt"))
    with pytest.raises(SystemExit):
        f.main(["--qa-port", "55439"])
    with pytest.raises(SystemExit):
        f.main(["--qa-only", "--qa-port", "55440"])
    with pytest.raises(ValueError):
        f.connect(f.BENCH, None, port=55439)
    dial.assert_not_called()
    f.connect(f.QA, None, port=55439)
    assert dial.call_args.kwargs["port"] == 55439
    assert dial.call_args.kwargs["host"] == "127.0.0.1"
