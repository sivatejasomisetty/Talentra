"""Publish only structural fields from the reviewed ChartDB export."""
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
diagram = json.loads((root / "docs/erd/talentra_chartdb_diagram.json").read_text(encoding="utf-8-sig"))
tables = {
    t["id"]: [t["schema"], t["name"], [
        [f["name"], f["type"]["name"], f["nullable"], f["primaryKey"]]
        for f in t["fields"]
    ]] for t in diagram["tables"]
}
# Composite foreign keys appear once per field pair in ChartDB.
links = sorted({(r["sourceTableId"], r["targetTableId"], r["name"])
                for r in diagram["relationships"]})
assert all(a in tables and b in tables for a, b, _ in links)
(root / "frontend/app/studio/map.json").write_text(
    json.dumps(dict(tables=tables, links=links), separators=(",", ":")), encoding="utf8")
print(len(tables), "tables,", len(links), "relationships")
