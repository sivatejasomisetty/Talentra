"""Exercise version selection with a Bash function in place of psql."""
import os
from pathlib import Path
import shutil
import subprocess

import pytest


def test_local_qa_stops_at_v026(tmp_path):
    bash = "C:/Program Files/Git/bin/bash.exe" if os.name == "nt" else shutil.which("bash")
    if not bash or not Path(bash).exists():
        pytest.skip("Requires Bash")
    (tmp_path / "scripts").mkdir()
    (tmp_path / "migrations").mkdir()
    runner = Path(__file__).resolve().parents[1] / "scripts/apply_migrations.sh"
    shutil.copyfile(runner, tmp_path / "scripts/apply_migrations.sh")
    for n in range(1, 30):
        (tmp_path / f"migrations/V{n:03}__sample.sql").write_text("-- fixture\n", encoding="ascii")
    stub = """
    psql() {
        if [[ " $* " != *" -c "* ]]; then cat >/dev/null; fi
    }
    source scripts/apply_migrations.sh "$@"
    """
    env = {k: v for k, v in os.environ.items() if k.upper() in {"SYSTEMROOT", "PATH", "TEMP", "TMP"}}
    env["DATABASE_URL"] = "fixture"
    for args, expected in [(("--through", "V026"), 26), ((), 29), (("--through", "V099"), 0),
                           (("--through", "26"), 0), (("--through",), 0)]:
        res = subprocess.run([bash, "--noprofile", "--norc", "-c", stub, "fixture", *args],
                             env=env, cwd=tmp_path, capture_output=True, text=True, timeout=90)
        assert (res.returncode == 0) == bool(expected), res.stderr
        assert [line.split("__")[0] for line in res.stdout.splitlines() if line.startswith("APPLY")] == [
            f"APPLY V{n:03}" for n in range(1, expected + 1)
        ]
