"""Compile structural metadata for Studio from reviewed DDL without running SQL.

Install pglast==8.9 for this build step. Do not emit defaults, policy bodies,
function source, samples, credentials or table data.
"""
import argparse
import json
import re
from pathlib import Path

from pglast import ast, parse_sql
from pglast.stream import RawStream

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "frontend/app/studio/map.json"


def key(ref):
    return f"{ref.schemaname}.{ref.relname}"


def names(attrs):
    return [a.sval for a in attrs or []]


def expanded(stmt, version):
    """Expand only reviewed, fixed FOREACH lists. Never evaluate arbitrary SQL."""
    if not isinstance(stmt, ast.DoStmt):
        yield stmt
        return
    block = stmt.args[0].arg.sval
    if not re.search(r"\b(?:CREATE|ALTER|DROP)\s+(?:TABLE|VIEW)\b", block, re.I):
        return
    if version not in {"V009", "V021", "V023"}:
        raise ValueError(f"Review dynamic DDL in {version}")
    array = re.search(r"ARRAY\s*\[(.*?)\]", block, re.S)[1]
    template = re.search(r"format\(\s*'(ALTER TABLE .*?)'", block, re.S)[1]
    for table in re.findall(r"'([\w.]+)'", array):
        sql = template.replace("%I", table).replace("%s", table)
        yield parse_sql(sql)[0].stmt


def compile_map():
    tables, foreign, rls, views, introduced = {}, {}, {}, [], {}
    runner = (ROOT / "scripts/apply_migrations.sh").read_text(encoding="utf8")
    ledger = re.search(r'CREATE TABLE IF NOT EXISTS public\.tal_schema_migration [^;]+;', runner)
    if not ledger:
        raise ValueError("Review the migration runner's ledger definition")
    definition = parse_sql(ledger[0])[0].stmt
    tables[key(definition.relation)] = columns = []
    introduced[key(definition.relation)] = "Runner"
    for item in definition.tableElts:
        add(columns, foreign, key(definition.relation), item)
    files = sorted((ROOT / "migrations").glob("V*.sql"))
    for i, path in enumerate(files, 1):
        version = path.name.split("__")[0]
        if version != f"V{i:03}":
            raise ValueError(f"Unexpected migration order at {version}")
        for parsed in parse_sql(path.read_text(encoding="utf-8-sig")):
            for stmt in expanded(parsed.stmt, version):
                if isinstance(stmt, ast.ViewStmt):
                    name = key(stmt.view)
                    views.append(name)
                    introduced[name] = version
                    tables[name] = [
                        [t.name or t.val.fields[-1].sval, None, None, False]
                        for t in stmt.query.targetList
                    ]
                elif isinstance(stmt, ast.CreateStmt):
                    name = key(stmt.relation)
                    introduced[name] = version
                    tables[name] = []
                    for item in stmt.tableElts:
                        add(tables[name], foreign, name, item)
                elif isinstance(stmt, ast.AlterTableStmt):
                    name = key(stmt.relation)
                    for cmd in stmt.cmds:
                        op = cmd.subtype.name
                        if op in {"AT_AddColumn", "AT_AddConstraint"}:
                            add(tables[name], foreign, name, cmd.def_)
                        elif op == "AT_DropConstraint":
                            foreign.pop((name, cmd.name), None)
                        elif op == "AT_SetNotNull":
                            next(c for c in tables[name] if c[0] == cmd.name)[2] = False
                        elif op in {"AT_EnableRowSecurity", "AT_ForceRowSecurity"}:
                            rls[name] = "forced" if op == "AT_ForceRowSecurity" else "enabled"
                        elif op not in {"AT_ValidateConstraint", "AT_DisableTrig", "AT_EnableTrig"}:
                            raise ValueError(f"Review {op} in {version}")
                elif isinstance(stmt, (ast.RenameStmt, ast.AlterObjectSchemaStmt)) or (
                    isinstance(stmt, ast.DropStmt)
                    and stmt.removeType.name in {"OBJECT_TABLE", "OBJECT_VIEW"}
                ):
                    raise ValueError(f"Review removed or renamed objects in {version}")

    links = []
    for (child, label), (parent, local, remote) in sorted(foreign.items()):
        if not local or len(local) != len(remote):
            raise ValueError(f"Unknown join keys for {child}.{label}")
        for table, fields in ((child, local), (parent, remote)):
            if not set(fields) <= {c[0] for c in tables[table]}:
                raise ValueError(f"Missing field in {table} for {label}")
        links.append([child, parent, label, local, remote])
    return dict(version=version, tables=tables, views=views, rls=rls,
                introduced=introduced, links=links)


def add(columns, foreign, table, item, field=None):
    if isinstance(item, ast.ColumnDef):
        columns.append([item.colname, RawStream()(item.typeName), True, False])
        for constraint in item.constraints or []:
            add(columns, foreign, table, constraint, item.colname)
        return
    kind = item.contype.name
    if kind in {"CONSTR_PRIMARY", "CONSTR_NOTNULL", "CONSTR_IDENTITY"}:
        for col in columns:
            if col[0] in ([field] if field else names(item.keys)):
                col[2] = False
                if kind == "CONSTR_PRIMARY":
                    col[3] = True
    elif kind == "CONSTR_FOREIGN":
        local = [field] if field else names(item.fk_attrs)
        # PostgreSQL shortens the longer component first for automatic
        # identifiers. All identifiers in this schema are ASCII.
        prefix, suffix = table.split(".")[1], "_".join(local)
        while len(prefix) + len(suffix) > 63 - len("__fkey"):
            if len(prefix) > len(suffix):
                prefix = prefix[:-1]
            else:
                suffix = suffix[:-1]
        label = item.conname or f"{prefix}_{suffix}_fkey"
        if (table, label) in foreign:
            raise ValueError(f"Duplicate key {table}.{label}")
        foreign[table, label] = key(item.pktable), local, names(item.pk_attrs)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = compile_map()
    result = json.dumps(data, separators=(",", ":"))
    if args.check:
        if TARGET.read_text(encoding="utf8") != result:
            raise SystemExit("Schema explorer is stale. Run python scripts/studio_schema.py")
    else:
        TARGET.write_text(result, encoding="utf8")
    print(data["version"], len(data["tables"]) - len(data["views"]), "tables,",
          len(data["views"]), "views,", len(data["links"]), "foreign keys,",
          len(data["rls"]), "tables with RLS")
