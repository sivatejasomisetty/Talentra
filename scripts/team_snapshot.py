"""Export, verify or restore the isolated Talentra laptop benchmark."""
import argparse
from getpass import getpass
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from time import monotonic

import psycopg

if __package__:
    from .archive_preflight import checksum, inspect_archive
else:
    from archive_preflight import checksum, inspect_archive

ROOT = Path(__file__).resolve().parents[1]
SOURCE = "talentra_bench"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def check_target(target):
    require(re.fullmatch("talentra_restore_[a-z0-9_]{1,40}", target),
            "Choose a fresh talentra_restore_<suffix> database.")


def evidence(conn, expected=5000000):
    require(type(expected) is int and 1000000 <= expected <= 5000000,
            "Expected application count must be between 1M and 5M.")
    conn.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
    conn.execute("SET LOCAL row_security = off")
    grants = conn.execute("""
        SELECT count(DISTINCT application_id) FROM recruitment.application_visibility_grant
        WHERE tenant_id='10000000-0000-4000-8000-000000000102'
          AND purpose_key='grant_purpose.placement_support' AND revoked_at IS NULL
          AND application_id IN (SELECT md5('talentra-scale-application-' || n)::uuid
                                 FROM generate_series(1,1000) n)
    """).fetchone()[0]
    if expected == 5000000:
        require(grants == 1000, "Final university visibility grants are incomplete.")
    for key, value in dict(candidates=1000000, jobs=100000, applications=expected).items():
        conn.execute("SELECT set_config(%s,%s,true)", ("talentra.expected_"+key, str(value)))
    script = (ROOT / "tests/benchmark_integrity.sql").read_text(encoding="utf-8")
    conn.execute(script[script.index("DO $$"):])
    ledger = dict(conn.execute("SELECT version,checksum FROM public.tal_schema_migration"))
    require(ledger, "Empty migration ledger.")
    tables = conn.execute("""
        SELECT n.nspname,c.relname,c.relrowsecurity,c.relforcerowsecurity
        FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE c.relkind IN ('r','p') AND n.nspname !~ '^pg_'
          AND n.nspname <> 'information_schema' ORDER BY 1,2
    """)
    result = dict(migrations=ledger, tables=[list(row) for row in tables])
    if expected < 5000000:
        result["partial_applications"] = expected
        result["visible_grants"] = grants
    return result


def verify(archive, manifest, expected):
    require(re.fullmatch("[A-Fa-f0-9]{64}", expected), "Supply the sender's SHA-256.")
    summary = json.loads(manifest.read_text(encoding="utf-8"))
    require(summary["source"] == SOURCE and summary["sha256"] == expected.lower(),
            "Manifest mismatch.")
    require(checksum(archive) == expected.lower(), "Archive checksum mismatch.")
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["export", "verify", "restore"])
    parser.add_argument("folder", type=Path)
    parser.add_argument("--bin")
    parser.add_argument("--user", default="postgres")
    parser.add_argument("--sha256", default="")
    targets = parser.add_mutually_exclusive_group()
    targets.add_argument("--target", default="")
    targets.add_argument("--new-local-benchmark", action="store_true",
                         help="Restore on a fresh laptop by creating talentra_bench. Fails if it already exists.")
    parser.add_argument("--partial-applications", type=int, help="Explicit exact count for an unfinished local benchmark")
    parser.add_argument("--prompt", action="store_true", help="Prompt locally for the export or restore password")
    args = parser.parse_args()
    require(not args.prompt or args.action != "verify", "Offline verification needs no credentials.")
    expected = args.partial_applications if args.partial_applications is not None else 5000000
    if args.partial_applications is not None:
        require(1000000 <= expected < 5000000, "Partial count must be in [1000000, 5000000).")
        print("PARTIAL benchmark. Final visibility grants may be incomplete.")
    folder = args.folder.resolve()
    require(not folder.is_relative_to(ROOT), "Keep snapshots outside the repository.")
    require(re.fullmatch("[a-zA-Z_][a-zA-Z0-9_]*", args.user), "Invalid role name.")
    require(args.user not in ("talentra_app", "talentra_worker"), "Use a local maintenance role.")
    if args.new_local_benchmark:
        require(args.action == "restore", "--new-local-benchmark requires restore.")
        # Always use createdb below. Never reuse a database, even after a failed restore.
        args.target = SOURCE
    elif args.action == "restore":
        check_target(args.target)
    for key in list(os.environ):
        if key.startswith("PG") and key != "PGPASSFILE":
            del os.environ[key]
    local = dict(host="127.0.0.1", port=5432, user=args.user, connect_timeout=8)
    flags = ["-h","127.0.0.1","-p","5432","-U",args.user,"-w"]

    child_env = None

    def prompt():
        nonlocal child_env
        if args.prompt:
            require(sys.stdin.isatty(), "Use an interactive terminal.")
            local["password"] = getpass("Local PostgreSQL password (hidden): ")
            child_env = dict(os.environ, PGPASSWORD=local["password"])

    def run(tool, *params):
        path = shutil.which(tool, path=args.bin)
        require(path, f"Cannot find {tool}. Specify --bin.")
        result = subprocess.run([path,*params], env=child_env if "-h" in params else None,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        require(result.returncode == 0, f"{tool} failed ({result.returncode}). Check roles, client version, disk and passfile.")

    archive, manifest = folder/"talentra.dump", folder/"manifest.json"
    if args.action == "export":
        require(not folder.exists(), "Choose a new export directory.")
        start = monotonic()
        prompt()
        with psycopg.connect(dbname=SOURCE, **local) as conn:
            checks = evidence(conn, expected)
            snapshot = conn.execute("SELECT pg_export_snapshot()").fetchone()[0]
            folder.mkdir(parents=True)
            run("pg_dump", *flags, "-Fc", "-Z", "1", "--no-tablespaces",
                "--snapshot", snapshot, "-f", str(archive), SOURCE)
            version = conn.info.server_version
        run("pg_restore", "--list", str(archive))
        summary = dict(source=SOURCE, server_version=version, evidence=checks,
                       sha256=checksum(archive), bytes=archive.stat().st_size,
                       export_and_check_seconds=round(monotonic()-start, 2))
        manifest.write_text(json.dumps(summary, indent=2), encoding="utf-8")
        print("Export complete. Share this digest independently:", summary["sha256"])
        return

    summary = verify(archive, manifest, args.sha256)
    binary = shutil.which("pg_restore", path=args.bin)
    require(binary, "Cannot find pg_restore. Specify --bin.")
    print("Checking the archive schema, migration checksums and every scale application offline.", flush=True)
    counts = inspect_archive(binary, archive, summary, expected, ROOT / "migrations")
    print(f"Archive {counts['version']}, checkout {counts['checkout']}. "
          f"{counts['tables']} tables, {counts['rls']} with RLS and {counts['forced']} forced.")
    print(f"Verified {counts['profiles']:,} profiles, {counts['jobs']:,} jobs, "
          f"{counts['applications']:,} consecutive applications and {counts['grants']:,} placement grants.")
    if expected < 5000000 and (args.action == "verify" or args.new_local_benchmark):
        print(f"After a verified restore and the loader's own checks, resume at {expected+1}.")
    if args.action == "verify":
        print("Offline verification passed. Restore and live permissions remain untested.")
        return
    prompt()
    start = monotonic()
    run("createdb", *flags, "--maintenance-db=postgres", "-T", "template0", args.target)
    run("pg_restore", *flags, "--exit-on-error", "--no-owner", "--no-tablespaces",
        "--single-transaction", "-d", args.target, str(archive))
    restored = monotonic()
    with psycopg.connect(dbname=args.target, **local) as conn:
        require(evidence(conn, expected) == summary["evidence"], "Migration or table/RLS inventory mismatch.")
    print(f"{args.target} restored in {restored-start:.2f}s. Validation took {monotonic()-restored:.2f}s.")


if __name__ == "__main__":
    try:
        main()
    except psycopg.Error as exc:
        sys.exit(f"Database check failed (SQLSTATE {exc.sqlstate or 'connection'}). Check local access and seed completion.")
    except (KeyError, TypeError, AttributeError, UnicodeError, json.JSONDecodeError):
        sys.exit("Invalid archive or manifest. Check the approved source files.")
    except (OSError, ValueError) as exc:
        sys.exit(str(exc))
