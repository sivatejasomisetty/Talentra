"""Small deterministic fixtures for the offline, pre-restore checks."""
import hashlib
from uuid import UUID

import pytest

from scripts import archive_preflight as checks


def identifier(kind, n):
    # Known seed format using PostgreSQL's UUID text layout.
    digest = hashlib.md5(f"talentra-scale-{kind}-{n}".encode(), usedforsecurity=False)
    return str(UUID(bytes=digest.digest())).encode()


def application(n):
    cycle, zero_based = divmod(n-1, 5)
    profile = zero_based + 1
    job = (cycle*7919 + profile*31) % 11 + 1
    return [identifier("application", n), checks.OWNER, identifier("job", job),
            identifier("profile", profile)]


@pytest.fixture()
def sample(monkeypatch, tmp_path):
    monkeypatch.setattr(checks, "PROFILES", 5)
    monkeypatch.setattr(checks, "JOBS", 11)
    prefix = checks.Prefix(23)
    profile = prefix.profile(["id"])
    for i in range(1, 6):
        profile([identifier("profile", i)])
    job = prefix.job(["id", "tenant_id", "public_id"])
    for i in range(1, 12):
        job([identifier("job", i), checks.OWNER, f"SCALE-JOB-{i:07d}".encode()])
    file = tmp_path / "V001__setup.sql"
    file.write_bytes(b"fixture")
    digest = checks.checksum(file)
    prefix.migration(["version", "checksum"])([b"V001", digest.encode()])
    add = prefix.application(["id", "tenant_id", "job_requirement_id", "candidate_profile_id"])
    return prefix, add, dict(visible_grants=0, migrations={"V001": digest})


def test_reconcile_unordered_prefix_across_five_rounds(sample, tmp_path):
    prefix, add, evidence = sample
    for n in reversed(range(1, 24)):
        add(application(n))
    out = prefix.reconcile(evidence, tmp_path)
    assert out == dict(profiles=5, jobs=11, applications=23, grants=0, version="V001", checkout="V001")
    with pytest.raises(checks.AuditError, match="Duplicate"):
        add(application(4))
    with pytest.raises(checks.AuditError, match="grant"):
        prefix.reconcile(dict(evidence, visible_grants=1), tmp_path)
    with pytest.raises(checks.AuditError, match="migration"):
        prefix.reconcile(dict(evidence, migrations={}), tmp_path)
    (tmp_path / "V001__setup.sql").write_bytes(b"changed")
    with pytest.raises(checks.AuditError, match="migration"):
        prefix.reconcile(evidence, tmp_path)


def test_missing_middle_or_unexpected_next_batch(sample, tmp_path):
    prefix, add, evidence = sample
    for n in range(1,24):
        if n != 12:
            add(application(n))
    with pytest.raises(checks.AuditError, match="missing"):
        prefix.reconcile(evidence, tmp_path)
    with pytest.raises(checks.AuditError, match="out-of-range"):
        add(application(24))


@pytest.mark.parametrize("field", range(4))
def test_mismatched_profile_job_owner_or_application(sample, field):
    _, add, _ = sample
    row = application(1)
    row[field] = checks.UNIVERSITY if field == 1 else application(2)[field]
    with pytest.raises(checks.AuditError):
        add(row)


def test_only_live_placement_grants_for_the_benchmark_university_count(sample):
    prefix, _, _ = sample
    add = prefix.visibility(["application_id", "tenant_id", "purpose_key", "revoked_at"])
    valid = [identifier("application", 5), checks.UNIVERSITY, b"grant_purpose.placement_support", b"\\N"]
    for i in range(4):
        invalid = valid.copy()
        invalid[i] = b"other"
        add(invalid)
    assert not prefix.grants
    add(valid)
    add(valid)
    assert len(prefix.grants) == 1


def test_inventory_requires_exact_manifest_and_boolean_flags():
    schema = """CREATE TABLE a.b (
CREATE TABLE a.c (
ALTER TABLE a.b ENABLE ROW LEVEL SECURITY;
ALTER TABLE ONLY a.b FORCE ROW LEVEL SECURITY;
"""
    valid = [["a","c",False,False],["a","b",True,True]]
    assert checks.inventory(schema,valid) == dict(tables=2,rls=1,forced=1)
    for bad in [valid[:1], valid+[valid[0]], [valid[0],["a","b",True,False]],
                [valid[0],["a","b",1,True]], [valid[0],["a","z",True,True]]]:
        with pytest.raises(checks.AuditError):
            checks.inventory(schema,bad)
