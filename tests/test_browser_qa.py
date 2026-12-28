"""Exercise the live browser runner's target checks without opening a database."""
from contextlib import nullcontext
from pathlib import Path
from types import SimpleNamespace
import sys
from unittest.mock import MagicMock

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import verify_browser_qa as qa
from scorecard import browser_evidence, WEB


def setup_db():
    db = MagicMock()
    db.info = SimpleNamespace(host=qa.HOST, port=qa.PORT, dbname=qa.DB, user="postgres")
    db.transaction.side_effect = nullcontext
    rows = {
        "pg_stat_ssl": [(True,)],
        "current_database": [(qa.DB, qa.HOST + "/32", qa.PORT, "postgres")],
        "tal_schema_migration": [(f"V{i:03}",) for i in range(1, 32)],
        "tenant.tenant": [(qa.uid(101), "DEMO-UNI"), (qa.uid(102), "DEMO-EMP")],
        "identity.user_account": [(qa.uid(i), True) for i in qa.ACTORS],
        "recruitment.application": [(1,)],
    }

    def execute(statement, params=None):
        if statement.startswith("UPDATE"):
            return SimpleNamespace(rowcount=1)
        items = next(v for k, v in rows.items() if k in statement)
        result = MagicMock()
        result.__iter__.return_value = items
        result.fetchone.return_value = items[0]
        return result

    db.execute.side_effect = execute
    return db, rows


@pytest.mark.parametrize("field,value", [
    ("port", 5432), ("host", "localhost"), ("dbname", "talentra_bench"), ("user", "talentra_app"),
])
def test_browser_qa_rejects_other_targets_before_sql(field, value):
    db, _ = setup_db()
    setattr(db.info, field, value)
    with pytest.raises(RuntimeError), qa.bindings(db, "https://browser.invalid"):
        pytest.fail("Test must not start")
    db.execute.assert_not_called()


@pytest.mark.parametrize("relation", [
    "pg_stat_ssl", "current_database", "tal_schema_migration", "tenant.tenant",
    "identity.user_account", "recruitment.application",
])
def test_browser_qa_rejects_other_fixtures_before_mapping(relation):
    db, rows = setup_db()
    rows[relation][-1] = (False,)
    with pytest.raises(RuntimeError), qa.bindings(db, "https://browser.invalid"):
        pytest.fail("Test must not start")
    assert all(call.args[0].startswith("SELECT") for call in db.execute.call_args_list)


def test_browser_failure_removes_only_the_identity_pairs_this_run_created():
    db, _ = setup_db()
    issuer = "https://browser.invalid"
    with pytest.raises(TimeoutError), qa.bindings(db, issuer):
        raise TimeoutError
    changes = [call.args for call in db.execute.call_args_list if call.args[0].startswith("UPDATE")]
    assert len(changes) == 2 * len(qa.ACTORS)
    for actor, (statement, params) in zip(qa.ACTORS, changes[len(qa.ACTORS):], strict=True):
        assert "WHERE id=%s AND external_auth_issuer=%s AND external_auth_subject=%s" in statement
        assert params == (qa.uid(actor), issuer, str(actor))


@pytest.mark.parametrize("change", ["extra", "duplicate", "missing", "status", "time", "actor"])
def test_reject_unreviewed_public_browser_capture(change):
    import json
    report = json.loads((WEB / "browser-qa.json").read_text(encoding="utf8"))
    browser_evidence(report)
    scenarios = report["scenarios"]
    if change == "extra":
        report["headers"] = {}
    if change == "duplicate":
        scenarios[0] = scenarios[1]
    if change == "missing":
        scenarios.pop()
    if change == "status":
        scenarios[-1]["status"] = 200
    if change == "time":
        report["checked_at"] = "2026-12-28"
    if change == "actor":
        scenarios[0]["user_id"] = 5
    with pytest.raises(ValueError):
        browser_evidence(report)
