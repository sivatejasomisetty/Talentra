"""Compare the public structural map against PostgreSQL without reading app rows."""
import json
from pathlib import Path

MAP = Path(__file__).resolve().parents[1] / "frontend/app/studio/map.json"

# One statement, one catalog snapshot. Ignore unrelated tables in public,
# which also contains the migration runner's ledger and extension objects.
CATALOG = """
WITH relations AS (
    SELECT c.oid, n.nspname || '.' || c.relname AS name, c.relkind,
           CASE WHEN c.relrowsecurity THEN
               CASE WHEN c.relforcerowsecurity THEN 'forced' ELSE 'enabled' END
           END AS rls
    FROM pg_catalog.pg_class c
    JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname::text = ANY(%s::text[])
      AND (n.nspname <> 'public' OR c.relname='tal_schema_migration')
      AND c.relkind IN ('r','p','v','m')
)
SELECT r.name, r.relkind::text, r.rls,
    (SELECT jsonb_agg(jsonb_build_array(
        a.attname, pg_catalog.format_type(a.atttypid,a.atttypmod), NOT a.attnotnull,
        EXISTS (SELECT FROM pg_catalog.pg_constraint pk
                WHERE pk.conrelid=r.oid AND pk.contype='p' AND a.attnum=ANY(pk.conkey))
    ) ORDER BY a.attnum)
    FROM pg_catalog.pg_attribute a
    WHERE a.attrelid=r.oid AND a.attnum>0 AND NOT a.attisdropped),
    (SELECT jsonb_agg(jsonb_build_array(
        ns.nspname || '.' || p.relname, f.conname,
        ARRAY(SELECT a.attname FROM unnest(f.conkey) WITH ORDINALITY k(num,pos)
              JOIN pg_catalog.pg_attribute a ON a.attrelid=r.oid AND a.attnum=k.num ORDER BY k.pos),
        ARRAY(SELECT a.attname FROM unnest(f.confkey) WITH ORDINALITY k(num,pos)
              JOIN pg_catalog.pg_attribute a ON a.attrelid=p.oid AND a.attnum=k.num ORDER BY k.pos)
    ) ORDER BY f.conname)
    FROM pg_catalog.pg_constraint f JOIN pg_catalog.pg_class p ON p.oid=f.confrelid
    JOIN pg_catalog.pg_namespace ns ON ns.oid=p.relnamespace
    WHERE f.conrelid=r.oid AND f.contype='f')
FROM relations r
"""


def column_signature(columns, view):
    if view:
        return [c[0] for c in columns]
    return [
        (field, kind.replace("character varying", "varchar").replace("character(", "char(")
         .replace("timestamp with time zone", "timestamptz").replace(", ", ","), nullable, pk)
        for field, kind, nullable, pk in columns
    ]


def check_catalog(db, version):
    model = json.loads(MAP.read_text(encoding="utf8"))
    # V031 changes only functions. Both versions share the same structural map.
    if model["version"] != version and (version, model["version"]) != ("V030", "V031"):
        raise ValueError("Schema explorer and disposable database target different migrations")
    tables = model["tables"]
    schemas = sorted({key.split(".")[0] for key in tables})
    expected = {table: [] for table in tables}
    for child, *link in model["links"]:
        expected[child].append(link)
    seen = set()
    for name, kind, rls, columns, links in db.execute(CATALOG, (schemas,)):
        if name not in tables:
            raise ValueError("Unexpected relation in a Talentra schema")
        seen.add(name)
        view = name in model["views"]
        if kind != ("v" if view else "r") or rls != model["rls"].get(name):
            raise ValueError(f"Relation type or row security differs for {name}")
        if column_signature(columns or [], view) != column_signature(tables[name], view):
            raise ValueError(f"Column definitions differ for {name}")
        if sorted(links or []) != sorted(expected[name]):
            raise ValueError(f"Foreign keys differ for {name}")
    if missing := tables.keys() - seen:
        raise ValueError(f"Missing relation {min(missing)}")
