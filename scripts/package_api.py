"""Build a standalone Talentra API wheel from Python sources only."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from zipfile import ZipFile

BACKEND = Path(__file__).resolve().parents[1] / "backend"


def build_wheel(destination):
    with TemporaryDirectory(prefix="talentra-wheel-") as tmp:
        source = Path(tmp) / "source"
        source.mkdir()
        shutil.copyfile(BACKEND / "pyproject.toml", source / "pyproject.toml")
        expected = set()
        for path in (BACKEND / "app").rglob("*.py"):
            name = path.relative_to(BACKEND)
            if not path.resolve().is_relative_to((BACKEND / "app").resolve()):
                raise RuntimeError("Package source outside API directory")
            expected.add(name.as_posix())
            (source / name.parent).mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, source / name)
        subprocess.run([sys.executable, "-m", "pip", "--isolated", "--disable-pip-version-check",
                        "wheel", "--no-build-isolation", "--no-index", "--no-deps",
                        "--wheel-dir", tmp, "."], cwd=source, check=True, timeout=120,
                       env={**os.environ, "PIP_CONFIG_FILE": os.devnull})
        wheel, = Path(tmp).glob("talentra_backend-*.whl")
        with ZipFile(wheel) as archive:
            files = {name for name in archive.namelist() if ".dist-info/" not in name}
            if files != expected or "app/main.py" not in files:
                raise RuntimeError("Wheel contents differ from backend Python modules")
        destination.mkdir(parents=True, exist_ok=True)
        return Path(shutil.copyfile(wheel, destination / wheel.name))


if __name__ == "__main__":
    artifact = build_wheel(BACKEND / "dist")
    print(artifact)
    print("SHA-256", hashlib.sha256(artifact.read_bytes()).hexdigest())
