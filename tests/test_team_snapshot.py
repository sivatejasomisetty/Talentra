import json
from unittest.mock import patch, Mock
import pytest
from scripts import team_snapshot as snap


def package(folder):
    archive = folder / "talentra.dump"
    archive.write_bytes(b"synthetic test fixture")
    digest = snap.checksum(archive)
    manifest = folder / "manifest.json"
    manifest.write_text(json.dumps(dict(source=snap.SOURCE, sha256=digest, evidence={})))
    return archive, manifest, digest


@pytest.mark.parametrize("target", ["talentra_bench", "postgres", "talentra_restore_", "talentra_restore_x/drop"])
def test_reject_existing_or_unsafe_names(target):
    with pytest.raises(ValueError):
        snap.check_target(target)


def test_corrupt_transfer(tmp_path):
    archive, manifest, digest = package(tmp_path)
    snap.verify(archive, manifest, digest)
    archive.write_bytes(b"changed")
    with pytest.raises(ValueError, match="checksum"):
        snap.verify(archive, manifest, digest)


def test_existing_database_stops_restore(tmp_path, monkeypatch):
    _, _, digest = package(tmp_path)
    monkeypatch.setattr(snap.sys, "argv", ["handoff", "restore", str(tmp_path),
        "--sha256", digest, "--target", "talentra_restore_team"])
    with patch.object(snap.shutil, "which", side_effect=lambda tool, path: tool), patch.object(
        snap.subprocess, "run", side_effect=[Mock(returncode=0), Mock(returncode=1)]
    ) as command:
        with pytest.raises(ValueError, match="createdb failed"):
            snap.main()
        assert [call.args[0][0] for call in command.call_args_list] == ["pg_restore", "createdb"]


def test_missing_final_grants_blocks_dump():
    connection = Mock()
    connection.execute.return_value.fetchone.return_value = (999,)
    with pytest.raises(ValueError, match="grants"):
        snap.evidence(connection)


def test_partial_export_keeps_grant_count_and_validation():
    conn = Mock()
    conn.execute.return_value = [(1, 2)]
    grants = Mock()
    grants.fetchone.return_value = (0,)
    conn.execute.side_effect = [None, None, grants, None, None, None, None,
                                [('V025','test')], [('analytics','fact',True,False)]]
    evidence = snap.evidence(conn, 3100000)
    assert evidence['partial_applications'] == 3100000
    assert evidence['visible_grants'] == 0
    assert any(call.args[-1] == ('talentra.expected_applications', '3100000')
               for call in conn.execute.call_args_list)
    assert any('DO $$' in call.args[0] for call in conn.execute.call_args_list)
