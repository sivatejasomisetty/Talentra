"""Reconcile an offline synthetic Talentra dump with the saved UTC benchmark."""
import argparse
from collections import Counter
from datetime import datetime, timezone
from functools import lru_cache
import json
from pathlib import Path
import re
import subprocess
import sys

if __package__:
    from .team_snapshot import ROOT, checksum, verify
else:
    from team_snapshot import ROOT, checksum, verify


class AuditError(ValueError):
    """A diagnostic safe to display without echoing an archive field."""


def require(condition, message):
    if not condition:
        raise AuditError(message)


TENANT = b"10000000-0000-4000-8000-000000000101"
JOBS = "recruitment.job_requirement"
APPLICATIONS = "recruitment.application"
LEDGER = "public.tal_schema_migration"
ROLES = {
    b"Graduate Software Engineer": "Software",
    b"Data Analyst": "Data",
    b"Frontend Engineer": "Frontend",
    b"Cloud Support Associate": "Cloud",
    b"Operations Specialist": "Operations",
}
STAFFING = {
    b"job_category.permanent": "Permanent",
    b"job_category.general_staffing": "General staffing",
    b"job_category.professional_staffing": "Professional staffing",
}
EMPLOYMENT = {
    b"employment_type.permanent": "Permanent",
    b"employment_type.contract": "Contract",
    b"employment_type.temporary": "Temporary",
}


@lru_cache(maxsize=4096)
def utc_day(raw):
    stamp = datetime.fromisoformat(raw.decode("ascii"))
    require(stamp.tzinfo is not None, "Submission timestamp lacks an offset.")
    return stamp.astimezone(timezone.utc).date().isoformat()


def copies(stream, handlers):
    """Accept only the project's simple pg_dump text COPY format. Never run SQL."""
    seen = set()
    for line in stream:
        if not line.startswith(b"COPY "):
            continue
        match = re.fullmatch(rb"COPY ([a-z_0-9]+\.[a-z_0-9]+) \(([a-z_0-9, ]+)\) FROM stdin;", line.rstrip())
        require(match, "Unsupported archive COPY format.")
        table = match[1].decode("ascii")
        require(table not in seen, "Repeated COPY block.")
        seen.add(table)
        columns = match[2].decode("ascii").split(", ")
        consume = handlers[table](columns) if table in handlers else None
        for row in stream:
            if row in (b"\\.\n", b"\\.\r\n"):
                break
            if consume:
                fields = row.rstrip(b"\r\n").split(b"\t")
                require(len(fields) == len(columns), "Malformed COPY row.")
                consume(fields)
        else:
            raise AuditError("Truncated COPY block.")
    require(handlers.keys() <= seen, "Expected table data missing.")
    return seen


def scan(binary, archive, handlers, *filters):
    command = [binary, "--data-only", "--no-owner", "--file=-", *filters, archive]
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as proc:
        try:
            seen = copies(proc.stdout, handlers)
        except BaseException:
            proc.kill()
            raise
        require(proc.wait() == 0, "Unable to read the complete archive.")
        return seen


class Audit:
    def __init__(self):
        self.jobs = {}
        self.ledger = {}
        self.people = set()
        self.daily = Counter()
        self.monthly = Counter()

    def jobs_handler(self, columns):
        key, owner, code, title, category, kind = map(columns.index, (
            "id", "tenant_id", "public_id", "title", "job_category_key", "employment_type_key"))

        def consume(row):
            if not row[code].startswith(b"SCALE-JOB-"):
                return
            require(row[owner] == TENANT and row[key] not in self.jobs, "Unexpected scale job owner or duplicate.")
            self.jobs[row[key]] = ROLES[row[title]], STAFFING[row[category]], EMPLOYMENT[row[kind]]
        return consume

    def ledger_handler(self, columns):
        version, digest = map(columns.index, ("version", "checksum"))

        def consume(row):
            name = row[version].decode("ascii")
            require(re.fullmatch(r"V[0-9]{3}", name) and name not in self.ledger, "Invalid migration ledger.")
            self.ledger[name] = row[digest].decode("ascii")
        return consume

    def application_handler(self, columns):
        job, owner, person, submitted, channel, stage = map(columns.index, (
            "job_requirement_id", "tenant_id", "candidate_profile_id", "submitted_at",
            "application_source_key", "application_status_key"))

        def consume(row):
            dimensions = self.jobs.get(row[job])
            if dimensions is None:
                return
            require(row[owner] == TENANT, "Application owner mismatch.")
            self.people.add(row[person])
            day = utc_day(row[submitted])
            require(row[channel].startswith(b"application_source.") and
                    row[stage].startswith(b"application_status."), "Invalid application dimension.")
            source = row[channel].removeprefix(b"application_source.").decode("ascii")
            status = row[stage].removeprefix(b"application_status.").decode("ascii")
            self.daily[day, source, status] += 1
            self.monthly[day[:7], *dimensions, source, status] += 1
        return consume

    def report(self, snapshot):
        require(len(self.jobs) == snapshot["jobs"], "Job count mismatch.")
        require(len(self.people) == snapshot["audit"]["applicants"], "Distinct applicant count mismatch.")
        require(self.daily.total() == snapshot["total"], "Submission count mismatch.")
        require([list(key) + [n] for key, n in sorted(self.daily.items())] == snapshot["cells"],
                "UTC submission cells disagree with the website.")
        return dict(at=snapshot["at"], version=max(self.ledger), checkedCells=len(self.daily),
                    jobs=[[*k, n] for k, n in sorted(Counter(self.jobs.values()).items())],
                    rows=[[*k, n] for k, n in sorted(self.monthly.items())])


def audit(folder, binary, digest):
    archive = folder / "talentra.dump"
    manifest = verify(archive, folder / "manifest.json", digest)
    evidence = manifest["evidence"]
    snapshot = json.loads((ROOT / "frontend/app/benchmark/results.json").read_bytes())
    require(manifest["bytes"] == archive.stat().st_size and
            evidence.get("partial_applications", 5000000) == snapshot["total"], "Manifest size or count mismatch.")
    data = Audit()
    scan(binary, archive, {JOBS: data.jobs_handler}, "-n", "recruitment", "-t", "job_requirement")
    tables = scan(binary, archive, {LEDGER: data.ledger_handler, APPLICATIONS: data.application_handler})
    expected = {f"{schema}.{name}" for schema, name, _, _ in evidence["tables"]}
    require(tables == expected and len(expected) == len(evidence["tables"]), "Table inventory mismatch.")
    require(data.ledger and data.ledger == evidence["migrations"], "Migration inventory mismatch.")
    files = sorted((ROOT / "migrations").glob("V*__*.sql"))[:len(data.ledger)]
    require({f.name.split("__")[0]: checksum(f) for f in files} == data.ledger, "Migration checksum mismatch.")
    require(checksum(archive) == digest.lower(), "Archive changed during inspection.")
    return dict(tables=len(tables), **data.report(snapshot))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--bin", type=Path, required=True)
    parser.add_argument("--sha256", required=True)
    args = parser.parse_args()
    output = ROOT / "benchmark-results/local-archive-qa.json"
    result = audit(args.folder, args.bin / "pg_restore", args.sha256)
    output.parent.mkdir(exist_ok=True)
    tmp = output.with_suffix(".tmp")
    tmp.write_bytes((json.dumps(result, separators=(",", ":")) + "\n").encode("utf-8"))
    tmp.replace(output)
    print(f"Matched {result['checkedCells']} UTC cells. Saved aggregate report to {output.name}.")


if __name__ == "__main__":
    try:
        main()
    except AuditError as error:
        sys.exit(str(error))
    except (OSError, ValueError, TypeError, KeyError, IndexError):
        # Archive contents and local paths must never be echoed on failure.
        sys.exit("Offline verification failed. Check the archive, snapshot, manifest and pg_restore version.")
