from pathlib import Path
import sys
from unittest.mock import MagicMock
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "benchmarks"))
import field_report
from qa_contention import CAMPUS, CASES, CONTEXT, GIG, WITHDRAW, WORKER, QA, REVOKE, SHARE, STUDENT, run_pair


def session(pid):
    c = MagicMock()
    c.info.dbname, c.info.host, c.info.port, c.info.user = QA, "127.0.0.1", 5432, "postgres"
    c.info.backend_pid = pid
    c.execute.return_value.fetchone.return_value = (True,)
    return c


@pytest.mark.parametrize("name", CASES)
def test_force_rollback_and_observe_blocker(name):
    a, b = session(1), session(2)
    run_pair(a, b, name)
    for c in (a, b):
        c.transaction.assert_called_once_with(force_rollback=True)
        assert c.execute.call_args_list[0].args == ("SET TRANSACTION READ WRITE",)
        c.execute.assert_any_call(CASES[name])
    assert "pg_blocking_pids" in a.execute.call_args.args[0]


def test_placement_race_uses_restricted_student_in_both_sessions():
    a, b = session(1), session(2)
    run_pair(a, b, CAMPUS)
    for c in (a, b):
        c.transaction.assert_called_once_with(force_rollback=True)
        c.execute.assert_any_call("SET LOCAL ROLE talentra_app")
        c.execute.assert_any_call(STUDENT)
    a.execute.assert_any_call(SHARE)
    b.execute.assert_any_call(REVOKE)


def test_benchmark_and_same_session_rejected_before_sql():
    a, b = session(1), session(1)
    with pytest.raises(ValueError):
        run_pair(a,b,"Wallet retry")
    b.info.backend_pid = 2
    b.info.dbname = field_report.BENCH
    with pytest.raises(ValueError):
        run_pair(a,b,"Wallet retry")
    a.execute.assert_not_called()
    b.execute.assert_not_called()


def test_missing_lock_is_not_a_pass():
    a,b = session(1),session(2)
    a.execute.return_value.fetchone.side_effect = [(True,), (False,), (False,)]
    with pytest.raises(ValueError, match="without waiting"):
        run_pair(a,b,"Gig acceptance")


def test_pair_requires_both_sessions_on_the_explicit_qa_port():
    a, b = session(1), session(2)
    a.info.port = 55439
    with pytest.raises(ValueError):
        run_pair(a, b, CAMPUS, port=55439)
    a.execute.assert_not_called()
    b.execute.assert_not_called()
    b.info.port = 55439
    with pytest.raises(ValueError):
        run_pair(a, b, CAMPUS)
    run_pair(a, b, CAMPUS, port=55439)


def test_scale_requires_all_counts_and_grants():
    report = {"audit":dict(applications=5000000,profiles=1000000,applicants=1000000,
                           jobs=100000,broken=0,missing=0,unassigned=0),"grants":1000}
    field_report.scale_gate(report)
    for key in report["audit"]:
        report["audit"][key] += 1
        with pytest.raises(ValueError):
            field_report.scale_gate(report)
        report["audit"][key] -= 1
    report["grants"] = 999
    with pytest.raises(ValueError):
        field_report.scale_gate(report)


def test_worker_withdrawal_waits_on_employer_acceptance():
    a, b = session(1), session(2)
    run_pair(a, b, GIG)
    for conn in (a, b):
        conn.execute.assert_any_call("SET LOCAL ROLE talentra_app")
    a.execute.assert_any_call(CONTEXT)
    a.execute.assert_any_call(CASES["Gig acceptance"])
    b.execute.assert_any_call(WORKER)
    b.execute.assert_any_call(WITHDRAW)


def test_primary_phone_creation_runs_as_candidate_and_requires_serialization():
    from qa_contention import ADD_PHONE, PERSONAL, PHONE
    a, b = session(1), session(2)
    run_pair(a, b, PHONE)
    for conn in (a, b):
        conn.execute.assert_any_call("SET LOCAL ROLE talentra_app")
        conn.execute.assert_any_call(PERSONAL)
        conn.execute.assert_any_call(ADD_PHONE)
        conn.transaction.assert_called_once_with(force_rollback=True)
