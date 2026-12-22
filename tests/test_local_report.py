import sys
from pathlib import Path
from unittest.mock import Mock

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "benchmarks"))
import local_report
import qa_local


def test_existing_qa_stops_before_any_other_action(monkeypatch):
    command = Mock(return_value=Mock(returncode=1, stderr=b"ERROR: already exists"))
    monkeypatch.setattr(qa_local.subprocess, "run", command)
    monkeypatch.setattr(Path, "exists", lambda self: True)
    save = Mock()
    qa_local.qa(None, save)
    assert command.call_count == 1
    assert command.call_args.args[0][-1] == "talentra_restore_qa"
    assert save.call_args.args[1]["steps"]["create"].startswith("failed")


def test_no_global_role_writes(monkeypatch):
    command = Mock(return_value=Mock(returncode=0, stderr=b""))
    monkeypatch.setattr(qa_local.subprocess, "run", command)
    monkeypatch.setattr(Path, "exists", lambda self: True)
    from unittest.mock import MagicMock
    monkeypatch.setattr(qa_local.psycopg, "connect", MagicMock())
    qa_local.qa(None, Mock())
    for call in command.call_args_list:
        assert call.kwargs["env"]["PGDATABASE"] == "talentra_restore_qa"
        assert call.kwargs["env"]["PGHOST"] == "127.0.0.1"
        sql = call.kwargs["input"] or b""
        assert b"CREATE ROLE" not in sql
        assert b"GRANT talentra_app TO" not in sql


def test_disagreeing_counts_block_timing(monkeypatch):
    from unittest.mock import MagicMock
    conn = MagicMock()
    conn.execute.return_value.fetchone.side_effect = [
        ({"cells":[["2026-01-01","campus","joined",3]],"total":3,"jobs":2},),
        ({"audit":{"applications":4,"jobs":2}},),
    ]
    monkeypatch.setattr(local_report, "write", Mock())
    with pytest.raises(ValueError, match="different"):
        local_report.collect(conn, 5)
    assert local_report.write.call_count == 2
