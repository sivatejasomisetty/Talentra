from io import BytesIO
import json

import pytest

from scripts.audit_archive import Audit, AuditError, ROOT, TENANT, copies, utc_day
from scripts.scorecard import archive_evidence


def test_published_categories_reconcile_even_when_grand_total_is_unchanged():
    archive = json.loads((ROOT / "frontend/app/studio/archive.json").read_bytes())
    snapshot = json.loads((ROOT / "frontend/app/benchmark/results.json").read_bytes())
    archive_evidence(snapshot, archive)
    archive["rows"][0][-1] += 1
    archive["rows"][1][-1] -= 1
    with pytest.raises(ValueError, match="source and status"):
        archive_evidence(snapshot, archive)


def test_archive_matches_utc_not_server_day():
    assert utc_day(b"2026-01-01 02:12:00+05:30") == "2025-12-31"
    with pytest.raises(AuditError):
        utc_day(b"2025-12-22 14:00:00")


@pytest.mark.parametrize("tail", [b"", b"bad\trow\n\\.\n", b"\\.\nCOPY a.b (id) FROM stdin;\n\\.\n"])
def test_incomplete_or_ambiguous_copy(tail):
    with pytest.raises(AuditError):
        copies(BytesIO(b"COPY a.b (id) FROM stdin;\n" + tail), {"a.b": lambda _: lambda row: None})


def test_synthetic_scope_and_mismatched_cells():
    data = Audit()
    data.ledger["V001"] = "fixture"
    add_job = data.jobs_handler("tenant_id id public_id title job_category_key employment_type_key".split())
    add_job([TENANT, b"j", b"SCALE-JOB-01", b"Frontend Engineer",
             b"job_category.professional_staffing", b"employment_type.contract"])
    add_job([TENANT, b"other", b"DEMO", b"Free text", b"", b""])
    add = data.application_handler("job_requirement_id tenant_id candidate_profile_id submitted_at "
                                   "application_source_key application_status_key".split())
    tail = [b"person-id", b"2025-12-22 01:00:00+05:30", b"application_source.direct", b"application_status.joined"]
    add([b"other", TENANT, *tail])
    with pytest.raises(AuditError, match="owner"):
        add([b"j", b"unrelated", *tail])
    add([b"j", TENANT, *tail])
    snapshot = dict(at="fixture", total=1, jobs=1, audit={"applicants": 1},
                    cells=[["2025-12-21", "direct", "joined", 1]])
    result = data.report(snapshot)
    assert result["rows"] == [["2025-12", "Frontend", "Professional staffing", "Contract", "direct", "joined", 1]]
    assert "person-id" not in json.dumps(result)
    snapshot["cells"][0][1] = "campus"
    with pytest.raises(AuditError, match="UTC"):
        data.report(snapshot)
