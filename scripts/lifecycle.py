"""Validate the development registers and project selected fields for review."""
import csv
import json
from pathlib import Path
import re

from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]
REGISTER = ROOT / "docs/ddd"


def unique(rows, column):
    index = {row[column]: row for row in rows}
    if not all(index) or len(index) != len(rows):
        raise ValueError(f"Duplicate or missing {column}")
    return index


def register(name, identifier):
    with (REGISTER / name).open(encoding="utf-8-sig", newline="") as source:
        rows = list(csv.DictReader(source))
    if not rows or any(None in row or any(not (v or "").strip() for k, v in row.items()
                                          if k != "artifact") for row in rows):
        raise ValueError(f"Missing or malformed fields in {name}")
    return unique(rows, identifier)


def check_contract(document, mapping, people, gates):
    schema = json.loads((ROOT / "docs/schemas/requirement-analysis.schema.json").read_bytes())
    Draft202012Validator(schema).validate(document)
    rules = unique(document["businessRules"], "id")
    requirements = unique(document["functionalRequirements"], "id")
    criteria = unique([c for f in requirements.values() for c in f["acceptanceCriteria"]], "id")
    if criteria.keys() != mapping.keys():
        raise ValueError("Every criterion needs one evidence entry")
    tested = {key: set() for key in rules}
    scenarios = []
    for req, requirement in requirements.items():
        ids = set(requirement["businessRuleIds"])
        if not ids or not ids <= rules.keys():
            raise ValueError(f"Unknown or missing rule for {req}")
        for criterion in requirement["acceptanceCriteria"]:
            key = criterion["id"]
            entry = mapping[key]
            if (entry["requirement"] != req or entry["stakeholder"] not in people
                    or entry["gate"] not in gates):
                raise ValueError(f"Incorrect requirement, stakeholder or gate for {key}")
            related = sorted(rule for rule in ids if key in rules[rule]["testIds"])
            if not related:
                raise ValueError(f"No matching rule for {key}")
            for rule in related:
                tested[rule].add(key)
            if entry["artifact"]:
                artifact = (ROOT / entry["artifact"]).resolve()
                if not artifact.is_relative_to(ROOT) or not artifact.is_file():
                    raise ValueError(f"Missing evidence for {key}")
            scenarios.append(dict(id=key, requirement=req, gate=entry["gate"], rules=related,
                                  owner=people[entry["stakeholder"]]["stakeholder"], expected=criterion["then"],
                                  coverage=entry["coverage"], remaining=entry["remaining"]))
    for key, rule in rules.items():
        if not tested[key] or sorted(tested[key]) != sorted(rule["testIds"]):
            raise ValueError(f"Unlinked acceptance criteria for {key}")
    return scenarios


def build_review():
    docket = json.loads((REGISTER / "talentra-requirements.json").read_bytes())
    people = register("stakeholder_register.csv", "stakeholder_id")
    mapping = register("acceptance_evidence.csv", "criterion")
    nfrs = register("nfr_register.csv", "nfr_id")
    review = (REGISTER / "gate_scorecard.md").read_text(encoding="utf8")
    phases = []
    for line in review.splitlines():
        if not re.match(r"^\| G\d+ \|", line):
            continue
        key, name, status, evidence, pending = (v.strip() for v in line.strip("|").split("|"))
        if status not in {"Partial", "Blocked"} or not all([name, evidence, pending]):
            raise ValueError("Review the gate and independent approval evidence before changing release status")
        evidence = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", evidence).replace("\x60", "")
        phases.append(dict(id=key, name=name, status=status, evidence=evidence, pending=pending))
    gates = unique(phases, "id")
    if list(gates) != [f"G{i}" for i in range(1, 9)]:
        raise ValueError("Expected eight ordered development gates")
    cases = check_contract(docket, mapping, people, gates)
    quality = [dict(id=key, name=r["quality_area"], status=r["status"], owner=r["owner"],
                    metric=r["metric_or_test"], pending=r["decision_needed"])
               for key, r in nfrs.items()]
    return dict(phases=phases, cases=cases, quality=quality,
                questions=sum(q["blocking"] for q in docket["openQuestions"]))
