"""Produce a deterministic ChartDB diagram in the repository's export format."""
from collections import defaultdict
from datetime import datetime, timezone
import json
from uuid import NAMESPACE_URL, uuid5

from schema_catalog import build_metadata
from studio_schema import ROOT

TARGET = ROOT / "docs/erd/talentra_chartdb_diagram.json"
# Fixed revision date for reproducible exports. This is a design artifact.
REVISION = datetime(2026, 12, 28, tzinfo=timezone.utc)
COLORS = ("#6255cc", "#298378", "#b56937", "#407db5", "#ad5287", "#527541")


def ident(*parts):
    return uuid5(NAMESPACE_URL, "talentra/erd/" + "/".join(parts)).hex


def generate():
    meta, _, _ = build_metadata()
    stamp = REVISION.isoformat(timespec="milliseconds").replace("+00:00", "Z")
    diagram_id = ident("design")
    common = dict(createdAt=int(REVISION.timestamp()) * 1000)
    entity = dict(**common, diagramId=diagram_id)
    diagram = dict(id=diagram_id, name="Talentra " + meta["version"], databaseType="postgresql",
                   createdAt=stamp, updatedAt=stamp, tables=[], relationships=[],
                   dependencies=[], areas=[], notes=[], customTypes=[])
    columns, checks, indices = defaultdict(list), defaultdict(list), defaultdict(dict)
    primary = {(c["schema"], c["table"], c["column"]) for c in meta["pk_info"]}
    unique = defaultdict(list)
    for col in meta["columns"]:
        columns[col["schema"], col["table"]].append(col)
    for check in meta["check_constraints"]:
        checks[check["schema"], check["table"]].append(check["expression"])
    for row in meta["indexes"]:
        indices[row["schema"], row["table"]].setdefault(row["name"], []).append(row)

    # Group tables into schema lanes, balancing their heights within each lane.
    # Leave room for long identifiers, checks, column lists and expanded indexes.
    x = 0
    for number, schema in enumerate(sorted({s for s, _ in columns})):
        group = [k for k in columns if k[0] == schema]
        lanes = [0] * min(3, (len(group) + 4) // 5)
        for pair in sorted(group, key=lambda k: (-len(columns[k]), k)):
            _, name = pair
            tid = ident(*pair)
            lane = lanes.index(min(lanes))
            fields, indexes = [], []
            for label, rows in indices[pair].items():
                first = rows[0]
                # A bare list of field IDs would misrepresent a partial or
                # functional index. These are documented in the dictionary.
                if first["predicate"] or not all(r["column"] for r in rows):
                    continue
                keys = [r["column"] for r in rows]
                if first["unique"]:
                    unique[pair].append(set(keys))
                indexes.append(dict(
                    **common, id=ident(tid, "index", label), name=label,
                    unique=first["unique"], isPrimaryKey=first["primary"],
                    type=first["index_type"], fieldIds=[ident(tid, k) for k in keys],
                ))
            for col in columns[pair]:
                key = col["name"]
                kind = {"character varying": "varchar", "character": "char", "integer": "int",
                        "timestamp with time zone": "timestamptz"}.get(col["type"], col["type"])
                field = dict(**common, id=ident(tid, key), name=key, type=dict(id=kind, name=kind),
                             primaryKey=(*pair, key) in primary, unique={key} in unique[pair],
                             nullable=col["nullable"], increment=col["is_identity"], isArray=False)
                if col["default"]:
                    field["default"] = col["default"]
                if col["character_maximum_length"]:
                    field["characterMaximumLength"] = col["character_maximum_length"]
                if col["precision"]:
                    field.update(col["precision"])
                fields.append(field)
            diagram["tables"].append(dict(
                **entity, id=tid, name=name, schema=schema, fields=fields, indexes=indexes,
                color=COLORS[number % len(COLORS)], isView=columns[pair][0]["view"],
                isMaterializedView=False, x=x + lane * 470, y=lanes[lane],
                checkConstraints=[dict(**common, id=ident(tid, "check", str(i)), expression=expr)
                                  for i, expr in enumerate(checks[pair])],
            ))
            lanes[lane] += 200 + 38 * (len(fields) + len(indexes) + len(checks[pair]))
        x += len(lanes) * 470 + 140

    groups = defaultdict(list)
    for fk in meta["fk_info"]:
        groups[fk["schema"], fk["table"], fk["foreign_key_name"]].append(fk)
    for (schema, table, label), pairs in groups.items():
        child = ident(schema, table)
        local = {k["column"] for k in pairs}
        singular = any(fields <= local for fields in unique[schema, table])
        for fk in pairs:
            # ChartDB uses the referenced table as the relationship source.
            parent = ident(fk["reference_schema"], fk["reference_table"])
            diagram["relationships"].append(dict(
                **entity, id=ident(child, "fk", label, fk["column"]), name=label,
                sourceSchema=fk["reference_schema"], targetSchema=schema,
                sourceTableId=parent, targetTableId=child,
                sourceFieldId=ident(parent, fk["reference_column"]),
                targetFieldId=ident(child, fk["column"]),
                sourceCardinality="one", targetCardinality="one" if singular else "many",
            ))
    return diagram


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    diagram = generate()
    result = json.dumps(diagram, separators=(",", ":"), ensure_ascii=False)
    if parser.parse_args().check:
        if TARGET.read_text(encoding="utf8") != result:
            raise SystemExit("Stale diagram. Run python scripts/chart_diagram.py")
    else:
        TARGET.write_text(result, encoding="utf8")
    print(len(diagram["tables"]), "relations,", len(diagram["relationships"]), "field pairs")
