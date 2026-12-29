"""Inspect a trusted, digest-checked custom dump without opening a database."""
import hashlib
import re
import subprocess


class AuditError(ValueError):
    """A diagnostic safe to display without echoing an archive field."""


def require(condition, message):
    if not condition:
        raise AuditError(message)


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
        require(len(columns) == len(set(columns)), "Repeated COPY column.")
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


def checksum(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def metadata(binary, archive, *options):
    result = subprocess.run([binary, *options, archive], stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL)
    require(result.returncode == 0, "Unable to inspect archive metadata.")
    return result.stdout.decode("utf8")


def inventory(schema, tables):
    # Only the existing Talentra simple schema.table identifiers are supported.
    name = r"([a-z_0-9]+\.[a-z_0-9]+)"
    created = re.findall(r"^CREATE TABLE " + name + r" \(", schema, re.M)
    enabled = set(re.findall(r"^ALTER TABLE (?:ONLY )?" + name +
                             r" ENABLE ROW LEVEL SECURITY;", schema, re.M))
    forced = set(re.findall(r"^ALTER TABLE (?:ONLY )?" + name +
                            r" FORCE ROW LEVEL SECURITY;", schema, re.M))
    require(created and len(created) == len(set(created)) and forced <= enabled <= set(created),
            "Unexpected archive table definitions.")
    expected = [[*t.split("."), t in enabled, t in forced] for t in created]
    require(isinstance(tables, list) and len(tables) == len(created) and
            all(isinstance(t, list) and len(t) == 4 and type(t[2]) is bool and type(t[3]) is bool
                and isinstance(t[0], str) and isinstance(t[1], str) for t in tables) and
            sorted(tables) == sorted(expected), "Archive table/RLS inventory mismatch.")
    return dict(tables=len(created), rls=len(enabled), forced=len(forced))


OWNER = b"10000000-0000-4000-8000-000000000101"
UNIVERSITY = b"10000000-0000-4000-8000-000000000102"
PROFILES = 1_000_000
JOBS = 100_000
TARGET = 5_000_000


def seed_id(kind, number):
    # Match the existing seed's PostgreSQL md5(text)::uuid identifiers.
    raw = hashlib.md5(f"talentra-scale-{kind}-{number}".encode(), usedforsecurity=False).hexdigest()
    return f"{raw[:8]}-{raw[8:12]}-{raw[12:16]}-{raw[16:20]}-{raw[20:]}".encode()


class Prefix:
    """Match unordered COPY rows to the scale seed without retaining application rows."""

    def __init__(self, count):
        self.profiles = {seed_id("profile", i): i for i in range(1, PROFILES + 1)}
        self.jobs = {seed_id("job", i): i for i in range(1, JOBS + 1)}
        self.rounds = {(i * 7919) % JOBS: i for i in range(5)}
        self.profile_seen = bytearray(PROFILES)
        self.job_seen = bytearray(JOBS)
        self.seen = bytearray(count)
        self.eligible = {seed_id("application", i) for i in range(1, min(1000, count) + 1)}
        self.grants = set()
        self.ledger = {}

    def profile(self, fields):
        key = fields.index("id")

        def add(row):
            number = self.profiles.get(row[key])
            if number:
                require(not self.profile_seen[number-1], "Repeated scale profile.")
                self.profile_seen[number-1] = 1
        return add

    def job(self, fields):
        key, tenant, code = map(fields.index, ("id", "tenant_id", "public_id"))

        def add(row):
            number = self.jobs.get(row[key])
            if number or row[code].startswith(b"SCALE-JOB-"):
                require(number and not self.job_seen[number-1] and row[tenant] == OWNER
                        and row[code] == f"SCALE-JOB-{number:07d}".encode(), "Invalid scale job.")
                self.job_seen[number-1] = 1
        return add

    def application(self, fields):
        key, tenant, job, person = map(fields.index, (
            "id", "tenant_id", "job_requirement_id", "candidate_profile_id"))

        def add(row):
            posting = self.jobs.get(row[job])
            if not posting:
                return
            candidate = self.profiles.get(row[person])
            require(candidate and row[tenant] == OWNER, "Invalid scale application owner or profile.")
            # seed/scale_applications.sql assigns one job per application round.
            batch = self.rounds.get((posting - 1 - candidate * 31) % JOBS)
            require(batch is not None, "Invalid scale job assignment.")
            n = batch * PROFILES + candidate
            require(n <= len(self.seen) and not self.seen[n-1] and row[key] == seed_id("application", n),
                    "Duplicate, out-of-range or inconsistent scale application.")
            self.seen[n-1] = 1
        return add

    def visibility(self, fields):
        key, tenant, purpose, revoked = map(fields.index, (
            "application_id", "tenant_id", "purpose_key", "revoked_at"))

        def add(row):
            if (row[tenant] == UNIVERSITY and row[purpose] == b"grant_purpose.placement_support"
                    and row[revoked] == b"\\N" and row[key] in self.eligible):
                self.grants.add(row[key])
        return add

    def migration(self, fields):
        key, digest = map(fields.index, ("version", "checksum"))

        def add(row):
            version = row[key].decode("ascii")
            require(version not in self.ledger, "Duplicate migration version.")
            self.ledger[version] = row[digest].decode("ascii")
        return add

    def reconcile(self, evidence, migrations):
        require(all(self.profile_seen) and all(self.job_seen) and all(self.seen),
                "The archive is missing scale profiles, jobs or applications.")
        grants = evidence.get("visible_grants") if len(self.seen) < TARGET else 1000
        require(type(grants) is int and len(self.grants) == grants, "Placement grant count mismatch.")
        files = sorted(migrations.glob("V*__*.sql"))
        versions = {f"V{i:03d}": checksum(f) for i, f in enumerate(files[:len(self.ledger)], 1)}
        require(self.ledger and self.ledger == evidence["migrations"] == versions and
                all(f.name.startswith(f"V{i:03d}__") for i,f in enumerate(files,1)),
                "Archive migration ledger differs from the manifest or checkout.")
        return dict(version=max(self.ledger), checkout=f"V{len(files):03d}",
                    profiles=len(self.profile_seen), jobs=len(self.job_seen),
                    applications=len(self.seen), grants=grants)


def inspect_archive(binary, archive, summary, expected, migrations):
    require(type(summary["bytes"]) is int and summary["bytes"] == archive.stat().st_size,
            "Archive size mismatch.")
    evidence = summary["evidence"]
    actual = evidence.get("partial_applications", TARGET)
    require(type(actual) is int and actual == expected and PROFILES <= actual <= TARGET
            and (actual < TARGET or not ({"partial_applications", "visible_grants"} & evidence.keys())),
            "Partial benchmark requires the same explicit count on both machines.")
    listing = metadata(binary, archive, "--list")
    version = re.search(r"^;\s+Dumped from database version: (\d+)\.(\d+)\b", listing, re.M)
    require(version and type(summary["server_version"]) is int
            and int(version[1])*10000 + int(version[2]) == summary["server_version"]
            and re.search(r"^;\s+dbname: talentra_bench\s*$", listing, re.M)
            and re.search(r"^;\s+Format: CUSTOM\s*$", listing, re.M),
            "Unexpected archive source, server version or format.")
    schema = metadata(binary, archive, "--schema-only", "--no-owner", "--file=-")
    counts = inventory(schema, evidence["tables"])
    prefix = Prefix(expected)
    handlers = {
        "public.tal_schema_migration": prefix.migration,
        "profile.candidate_profile": prefix.profile,
        "recruitment.job_requirement": prefix.job,
        "recruitment.application": prefix.application,
        "recruitment.application_visibility_grant": prefix.visibility,
    }
    filters = [arg for table in handlers for arg in ("-t", table.split(".")[1])]
    scan(binary, archive, handlers, *filters)
    result = prefix.reconcile(evidence, migrations)
    require(checksum(archive) == summary["sha256"], "Archive changed during verification.")
    return {**counts, **result}
