"""Run the already-built, offline sample UI on loopback with test passwords."""
import os
import shutil
import subprocess
import sys
import warnings
from getpass import GetPassWarning, getpass
from pathlib import Path

if __name__ == "__main__":
    warnings.simplefilter("error", GetPassWarning)
    if not sys.stdin.isatty() or os.getenv("VERCEL") or os.getenv("TALENTRA_API_ORIGIN"):
        sys.exit("Use an interactive local terminal and a demo build without an API origin.")
    root = Path(__file__).resolve().parents[1] / "frontend"
    entry = root / "node_modules/next/dist/bin/next"
    if not (root / ".next/BUILD_ID").is_file() or not entry.is_file():
        sys.exit("Build frontend first with npm ci and npm run build.")
    password = getpass("Choose the shared local test password (hidden): ")
    if not 1 <= len(password) <= 128:
        sys.exit("Choose a nonempty test password of at most 128 characters.")
    sys.exit(subprocess.call(
        [shutil.which("node") or "node", str(entry), "start", "-H", "127.0.0.1", "-p", "3171"],
        cwd=root, env=dict(os.environ, TALENTRA_DEMO_PASSWORD=password),
    ))
