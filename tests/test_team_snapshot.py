import json
from unittest.mock import patch, Mock
import pytest
from scripts import team_snapshot as snap


@pytest.fixture
def checked(monkeypatch):
    inspection = Mock(return_value=dict(version="V024", checkout="V031", tables=99, rls=70,
                                      forced=1, profiles=1000000, jobs=100000, grants=0,
                                      applications=3100000))
    monkeypatch.setattr(snap, "inspect_archive", inspection)
    return inspection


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


@pytest.mark.parametrize("target", [["--target", "talentra_restore_team"], ["--new-local-benchmark"]])
def test_existing_database_stops_restore(tmp_path, monkeypatch, target, checked):
    _, _, digest = package(tmp_path)
    monkeypatch.setattr(snap.sys, "argv", ["handoff", "restore", str(tmp_path),
        "--sha256", digest, *target])
    with patch.object(snap.shutil, "which", side_effect=lambda tool, path: tool), patch.object(
        snap.subprocess, "run", return_value=Mock(returncode=1)
    ) as command:
        with pytest.raises(ValueError, match="createdb failed"):
            snap.main()
        checked.assert_called_once()
        assert [call.args[0][0] for call in command.call_args_list] == ["createdb"]
        assert command.call_args_list[-1].args[0][-1] == (
            snap.SOURCE if target == ["--new-local-benchmark"] else target[-1])


def test_new_laptop_restores_partial_and_validates(tmp_path, monkeypatch, checked):
    archive, manifest, digest = package(tmp_path)
    data = json.loads(manifest.read_text())
    data["evidence"] = {"partial_applications": 3100000}
    manifest.write_text(json.dumps(data))
    monkeypatch.setattr(snap.sys, "argv", ["handoff", "restore", str(tmp_path),
        "--sha256", digest, "--new-local-benchmark", "--partial-applications", "3100000"])
    with patch.object(snap.shutil, "which", side_effect=lambda tool, path: tool), patch.object(
        snap.subprocess, "run", return_value=Mock(returncode=0)
    ) as command, patch.object(snap.psycopg, "connect") as connect, patch.object(
        snap, "evidence", return_value=data["evidence"]
    ) as check:
        snap.main()
        checked.assert_called_once_with("pg_restore", archive, data, 3100000, snap.ROOT / "migrations")
        create, restore = [call.args[0] for call in command.call_args_list]
        assert create[0] == "createdb" and create[-1] == snap.SOURCE
        assert restore[-3:] == ["-d", snap.SOURCE, str(archive)]
        assert "--single-transaction" in restore
        assert connect.call_args.kwargs["dbname"] == snap.SOURCE
        assert check.call_args.args[1] == 3100000


def test_refuse_changed_manifest_before_password_or_database(tmp_path, monkeypatch):
    _, manifest, digest = package(tmp_path)
    data = json.loads(manifest.read_bytes())
    data["bytes"] = 1
    manifest.write_text(json.dumps(data))
    monkeypatch.setattr(snap.sys, "argv", ["handoff", "restore", str(tmp_path), "--sha256", digest,
                                         "--new-local-benchmark", "--prompt"])
    with patch.object(snap.shutil, "which", return_value="pg_restore"), patch.object(
        snap.subprocess, "run"
    ) as run, patch.object(snap.psycopg, "connect") as connect, patch.object(snap, "getpass") as ask:
        with pytest.raises(ValueError, match="size mismatch"):
            snap.main()
        ask.assert_not_called()
        run.assert_not_called()
        connect.assert_not_called()


def test_restore_prompts_only_after_verification_and_keeps_input_out_of_argv(
        tmp_path, monkeypatch, checked, capsys):
    _, _, digest = package(tmp_path)
    monkeypatch.setattr(snap.sys, "argv", ["handoff", "restore", str(tmp_path), "--sha256", digest,
                                          "--prompt", "--target", "talentra_restore_team"])
    value = object()

    def local_prompt(_):
        checked.assert_called_once()
        return value

    with patch.object(snap.shutil, "which", side_effect=lambda tool, path: tool), patch.object(
        snap.sys.stdin, "isatty", return_value=True
    ), patch.object(snap, "getpass", side_effect=local_prompt) as ask, patch.object(
        snap.subprocess, "run", return_value=Mock(returncode=0)
    ) as run, patch.object(snap.psycopg, "connect") as connect, patch.object(snap, "evidence", return_value={}):
        snap.main()
        ask.assert_called_once()
        assert connect.call_args.kwargs["password"] is value
        for call in run.call_args_list:
            assert call.kwargs["env"]["PGPASSWORD"] is value
            assert value not in call.args[0]
        assert repr(value) not in capsys.readouterr().out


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
