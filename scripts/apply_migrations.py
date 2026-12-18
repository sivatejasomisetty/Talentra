#!/usr/bin/env python3
"""Windows-compatible PostgreSQL/Neon migration runner for Talentra.

Modes:
  python scripts/apply_migrations.py --check
  python scripts/apply_migrations.py --status
  python scripts/apply_migrations.py --apply
"""

from __future__ import annotations

import argparse
import hashlib
import os
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import urlparse

import psycopg
from dotenv import load_dotenv

MIGRATION_FILE_RE = re.compile(r"^V(\d{3})__([a-z0-9_]+)\.sql$")
# Deterministic 64-bit signed int key for Talentra migration advisory lock.
ADVISORY_LOCK_KEY = 6071195550750036545
EXPECTED_PG_MAJOR = 18


@dataclass(frozen=True)
class MigrationFile:
    version_num: int
    version: str
    file_name: str
    path: Path
    checksum: str


def repo_root() -> Path:
    return Path(__file__).resolve().parent.parent


def load_config(root: Path) -> tuple[str, str, str]:
    env_path = root / ".env"
    if not env_path.exists():
        raise RuntimeError(f"Missing .env file at {env_path}")
    load_dotenv(env_path, override=False)

    database_url = os.environ.get("DATABASE_URL", "").strip()
    if not database_url:
        raise RuntimeError("DATABASE_URL is not set in .env")

    expected_db = os.environ.get("NEON_EXPECTED_DATABASE", "talentradb").strip()
    expected_endpoint = os.environ.get("NEON_EXPECTED_ENDPOINT", "").strip()
    if not expected_endpoint:
        raise RuntimeError(
            "NEON_EXPECTED_ENDPOINT must be set in .env to guard against writing to the wrong branch"
        )

    parsed = urlparse(database_url)
    host = (parsed.hostname or "").strip().lower()
    if not host:
        raise RuntimeError("Could not parse hostname from DATABASE_URL")
    if "-pooler." in host:
        raise RuntimeError(
            f"Refusing to run migrations on a pooled endpoint ({host}); configure the direct endpoint."
        )
    if host != expected_endpoint.lower():
        raise RuntimeError(
            f"Connected host mismatch: DATABASE_URL targets '{host}', expected '{expected_endpoint}'."
        )

    url_db = (parsed.path or "").lstrip("/")
    if url_db != expected_db:
        raise RuntimeError(
            f"Database name mismatch in DATABASE_URL: got '{url_db}', expected '{expected_db}'."
        )

    return database_url, expected_db, host


def discover_migrations(migrations_dir: Path) -> list[MigrationFile]:
    if not migrations_dir.is_dir():
        raise RuntimeError(f"Migrations directory not found: {migrations_dir}")

    found: list[MigrationFile] = []
    for path in sorted(migrations_dir.glob("V*.sql")):
        match = MIGRATION_FILE_RE.match(path.name)
        if not match:
            raise RuntimeError(
                f"Invalid migration filename '{path.name}'. Expected V###__snake_case_name.sql"
            )
        num = int(match.group(1))
        version = f"V{match.group(1)}"
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        found.append(
            MigrationFile(
                version_num=num,
                version=version,
                file_name=path.name,
                path=path,
                checksum=digest,
            )
        )

    if not found:
        raise RuntimeError(f"No migration files found in {migrations_dir}")

    found.sort(key=lambda m: m.version_num)

    # Validate strict sequential numbering from V001 with no duplicates or gaps.
    seen_versions: set[int] = set()
    for expected_idx, item in enumerate(found, start=1):
        if item.version_num in seen_versions:
            raise RuntimeError(f"Duplicate migration version detected: {item.version}")
        if item.version_num != expected_idx:
            raise RuntimeError(
                f"Missing or out-of-sequence migration version: expected V{expected_idx:03d}, found {item.version}"
            )
        seen_versions.add(item.version_num)

    return found


def verify_database_target(
    conn: psycopg.Connection, expected_db: str
) -> tuple[str, int, str, str]:
    with conn.cursor() as cur:
        cur.execute(
            """
            SELECT
                current_database(),
                current_setting('server_version_num')::int / 10000 AS pg_major,
                version(),
                current_user,
                pg_is_in_recovery()
            """
        )
        row = cur.fetchone()
        if row is None:
            raise RuntimeError("Failed to query database metadata")
        db_name, pg_major, full_version, current_user, in_recovery = row

    if db_name != expected_db:
        raise RuntimeError(
            f"Connected database mismatch: current_database()='{db_name}', expected '{expected_db}'"
        )
    if int(pg_major) != EXPECTED_PG_MAJOR:
        raise RuntimeError(
            f"PostgreSQL major version mismatch: got {pg_major}, expected {EXPECTED_PG_MAJOR}"
        )
    if in_recovery:
        raise RuntimeError("Connected endpoint is read-only (in recovery); refusing writes.")

    return db_name, int(pg_major), str(full_version), str(current_user)


def fetch_applied_migrations(
    conn: psycopg.Connection,
) -> dict[str, tuple[str, str, str]]:
    with conn.cursor() as cur:
        cur.execute("SELECT to_regclass('public.tal_schema_migration') IS NOT NULL")
        exists = bool(cur.fetchone()[0])
        if not exists:
            return {}
        cur.execute(
            """
            SELECT version, file_name, checksum, installed_at::text
            FROM public.tal_schema_migration
            ORDER BY version
            """
        )
        return {
            row[0]: (row[1], row[2], row[3])
            for row in cur.fetchall()
        }


def ensure_ledger_table(conn: psycopg.Connection) -> None:
    with conn.transaction():
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS public.tal_schema_migration (
                version varchar(20) PRIMARY KEY,
                file_name text NOT NULL,
                checksum char(64) NOT NULL,
                installed_at timestamptz NOT NULL DEFAULT now()
            );
            """
        )


def validate_against_ledger(
    migrations: list[MigrationFile],
    applied: dict[str, tuple[str, str, str]],
) -> tuple[list[MigrationFile], list[str]]:
    pending: list[MigrationFile] = []
    errors: list[str] = []

    known_versions = {m.version for m in migrations}
    for applied_ver in sorted(applied):
        if applied_ver not in known_versions:
            errors.append(
                f"Applied version {applied_ver} exists in database ledger but is missing locally."
            )

    for mig in migrations:
        if mig.version in applied:
            applied_file, applied_checksum, _ = applied[mig.version]
            if applied_checksum != mig.checksum:
                errors.append(
                    f"Checksum mismatch for applied migration {mig.version} ({mig.file_name}): "
                    f"db={applied_checksum}, local={mig.checksum}. Create a new migration instead of editing history."
                )
            elif applied_file != mig.file_name:
                errors.append(
                    f"Filename mismatch for {mig.version}: db={applied_file}, local={mig.file_name}"
                )
        else:
            pending.append(mig)

    return pending, errors


def print_status(
    migrations: list[MigrationFile],
    applied: dict[str, tuple[str, str, str]],
) -> None:
    print(f"{'Version':<8} {'Status':<16} {'Checksum (sha256[:12])':<24} {'File'}")
    print("-" * 86)
    for mig in migrations:
        if mig.version in applied:
            _, db_sum, installed_at = applied[mig.version]
            status = "APPLIED" if db_sum == mig.checksum else "CHECKSUM_MISMATCH"
            info = f"{status} ({installed_at[:19]})"
        else:
            info = "PENDING"
        print(f"{mig.version:<8} {info:<16} {mig.checksum[:12]:<24} {mig.file_name}")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Talentra PostgreSQL/Neon Python migration runner"
    )
    mode_group = parser.add_mutually_exclusive_group(required=True)
    mode_group.add_argument(
        "--check",
        action="store_true",
        help="Validate endpoint, database, PG version, migration ordering, and checksums (read-only)",
    )
    mode_group.add_argument(
        "--status",
        action="store_true",
        help="Display applied/pending status of all migrations (read-only)",
    )
    mode_group.add_argument(
        "--apply",
        action="store_true",
        help="Apply pending migrations in order, one transaction per migration",
    )
    args = parser.parse_args()

    root = repo_root()
    try:
        database_url, expected_db, verified_host = load_config(root)
        migrations = discover_migrations(root / "migrations")
    except Exception as exc:
        print(f"[ERROR] Configuration/discovery failed: {exc}", file=sys.stderr)
        return 1

    conn: psycopg.Connection | None = None
    lock_acquired = False
    try:
        # autocommit=True gives us explicit control over each migration's own transaction block.
        conn = psycopg.connect(database_url, autocommit=True)
        db_name, pg_major, full_version, current_user = verify_database_target(
            conn, expected_db
        )

        print(f"Endpoint verified : {verified_host}")
        print(f"Database verified : {db_name} (PG {pg_major})")
        print(f"Connected user    : {current_user}")
        print(f"Server version    : {full_version}")
        print(f"Migrations found  : {len(migrations)} ({migrations[0].version}..{migrations[-1].version})")

        if args.check or args.status:
            applied = fetch_applied_migrations(conn)
            pending, errors = validate_against_ledger(migrations, applied)
            if args.status:
                print()
                print_status(migrations, applied)
            print()
            print(f"Applied: {len(applied)} | Pending: {len(pending)}")
            if errors:
                for err in errors:
                    print(f"[ERROR] {err}", file=sys.stderr)
                return 1
            print("[OK] Check passed.")
            return 0

        # --apply mode: acquire advisory lock first
        with conn.cursor() as cur:
            cur.execute("SELECT pg_try_advisory_lock(%s)", (ADVISORY_LOCK_KEY,))
            lock_acquired = bool(cur.fetchone()[0])
        if not lock_acquired:
            print(
                "[ERROR] Could not acquire PostgreSQL migration advisory lock; another migration may be running.",
                file=sys.stderr,
            )
            return 1

        ensure_ledger_table(conn)
        applied = fetch_applied_migrations(conn)
        pending, errors = validate_against_ledger(migrations, applied)
        if errors:
            for err in errors:
                print(f"[ERROR] {err}", file=sys.stderr)
            return 1

        if not pending:
            print("[OK] All migrations are already applied.")
            return 0

        for mig in pending:
            print(f"APPLY {mig.file_name} (sha256={mig.checksum[:12]}...) ... ", end="", flush=True)
            sql_text = mig.path.read_text(encoding="utf-8")
            with conn.transaction():
                conn.execute(sql_text)
                conn.execute(
                    """
                    INSERT INTO public.tal_schema_migration(version, file_name, checksum)
                    VALUES (%s, %s, %s)
                    """,
                    (mig.version, mig.file_name, mig.checksum),
                )
            print("OK")

        print(f"[OK] Applied {len(pending)} migration(s) cleanly.")
        return 0
    except Exception as exc:
        print(f"\n[ERROR] Migration runner failed: {exc}", file=sys.stderr)
        return 1
    finally:
        if conn is not None:
            if lock_acquired:
                try:
                    conn.execute("SELECT pg_advisory_unlock(%s)", (ADVISORY_LOCK_KEY,))
                except Exception:
                    pass
            try:
                conn.close()
            except Exception:
                pass


if __name__ == "__main__":
    raise SystemExit(main())
