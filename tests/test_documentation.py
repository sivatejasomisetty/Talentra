"""Independently compare committed deliverables without the SQL parser dependency."""
from collections import Counter
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs"
MODEL = json.loads((ROOT / "frontend/app/studio/map.json").read_text(encoding="utf8"))


def test_chart_resolves_column_pairs_instead_of_cross_products():
    diagram = json.loads((DOC / "erd/talentra_chartdb_diagram.json").read_text(encoding="utf8"))
    names = {}
    columns = {}
    for table in diagram["tables"]:
        tid = table["id"]
        names[tid] = fq = table["schema"] + "." + table["name"]
        columns[tid] = {c["id"]: c["name"] for c in table["fields"]}
        assert list(columns[tid].values()) == [c[0] for c in MODEL["tables"][fq]]
        for index in table["indexes"]:
            assert set(index["fieldIds"]) <= columns[tid].keys()
    assert Counter(names.values()) == Counter(MODEL["tables"].keys())
    actual = Counter()
    for link in diagram["relationships"]:
        child, parent = link["targetTableId"], link["sourceTableId"]
        actual[names[child], names[parent], link["name"], columns[child][link["targetFieldId"]],
               columns[parent][link["sourceFieldId"]]] += 1
    assert actual == Counter((child, parent, label, left, right)
                             for child, parent, label, local, remote in MODEL["links"]
                             for left, right in zip(local, remote, strict=True))


def test_dictionary_model_constraints_and_counts():
    source = (DOC / "data_dictionary.html").read_text(encoding="utf8")
    data, _ = json.JSONDecoder().raw_decode(source.split("const DICT = ", 1)[1])
    tables = {t["fqName"]: t for s in data["schemas"] for t in s["tables"]}
    assert tables.keys() == MODEL["tables"].keys()
    assert data["summary"]["fks"] == len(MODEL["links"])
    assert data["summary"]["indexes"] == sum(len(t["indexes"]) for t in tables.values())
    assert data["summary"]["columns"] == sum(map(len, MODEL["tables"].values()))
    assert {k for k, t in tables.items() if "Enabled" in t["rls"]} == MODEL["rls"].keys()
    assert {k for k, t in tables.items() if t["exclusions"]} == {
        "analytics.dim_job_version", "gig.worker_availability", "gig.gig_assignment",
        "licensing.subscription_period",
    }
    for key, columns in MODEL["tables"].items():
        documented = tables[key]["columns"]
        assert [c["name"] for c in documented] == [c[0] for c in columns]
        for column, (_, _, nullable, pk) in zip(documented, columns, strict=True):
            assert column["nullableReason"] and column["sensitivity"]
            if key not in MODEL["views"]:
                assert column["nullable"] == nullable and column["isPk"] == pk
    assert sorted([table, fk["target"], fk["name"], fk["local"], fk["remote"]]
                  for table, t in tables.items() for fk in t["foreignKeys"]) == sorted(MODEL["links"])
    contact = tables["profile.candidate_contact"]["columns"]
    owner = next(c for c in contact if c["name"] == "candidate_profile_id")
    assert not owner["isUnique"]
    assert any("WHERE" in label and "is_primary" in label for label in owner["uniqueConstraints"])
    month = next(c for c in tables["analytics.dim_day"]["columns"] if c["name"] == "month_start")
    assert month["generated"] and not month["insertRequired"]
