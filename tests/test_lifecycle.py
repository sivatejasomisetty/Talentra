import json

import pytest

from scripts import lifecycle as lc


def test_review_matches_the_published_registers():
    report = lc.build_review()
    assert report == json.loads((lc.ROOT / "frontend/app/evidence/review.json").read_bytes())
    assert [g["id"] for g in report["phases"] if g["status"] == "Blocked"] == ["G4", "G8"]
    assert len(report["cases"]) == 11
    assert len(report["quality"]) == 9
    assert report["questions"] == 4


@pytest.mark.parametrize("fault", ["rule", "duplicate", "missing", "owner", "gate", "evidence", "requirement"])
def test_dangling_or_duplicate_acceptance_evidence_is_rejected(fault):
    docket = json.loads((lc.REGISTER / "talentra-requirements.json").read_bytes())
    owners = lc.register("stakeholder_register.csv", "stakeholder_id")
    mapping = lc.register("acceptance_evidence.csv", "criterion")
    if fault == "rule":
        docket["businessRules"][0]["testIds"].append("AC-003")
    elif fault == "duplicate":
        docket["functionalRequirements"][0]["acceptanceCriteria"][0]["id"] = "AC-002"
    elif fault == "missing":
        del mapping["AC-001"]
    else:
        field = {"owner":"stakeholder", "evidence":"artifact"}.get(fault, fault)
        mapping["AC-001"][field] = "missing"
    with pytest.raises(ValueError):
        lc.check_contract(docket, mapping, owners, {f"G{i}" for i in range(1,9)})
