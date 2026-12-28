# Schema explorer and ERD

## Website

The schema explorer at `/studio?view=schema` uses the migration runner's ledger definition and ordered SQL through V030. Its offline model includes 105 migration tables, the ledger, five views and 309 foreign keys. Row security is declared on 77 tables. A runtime role's effective access still depends on grants, active policies and the authenticated request context.

Run these commands from the repository root in a development environment.

```sh
python -m pip install "pglast==8.9"
python scripts/studio_schema.py
python scripts/studio_schema.py --check
node --test frontend/schema.test.mjs
```

The generator parses SQL without connecting to PostgreSQL. Review generated metadata before publishing. The output includes field names, table field types, nullability, primary and foreign keys, declared row security and introduction versions. Views show projected names only. Update the parser and tests when adding new forms of DDL, especially dynamic SQL. CI checks reproducibility. A catalog comparison on an approved migrated database remains necessary to verify deployed state.

Each arrow points from referencing columns to referenced columns in the same order. The shortest path can traverse either way. Shared lookup, tenant and account references receive lower priority when breaking ties. Foreign keys describe structural relationships. They cannot establish which users may read the records. The **Campus access** example needs an active grant and the relevant access checks.

The [QA workflow](../gate_review.md#quick-role-verification) runs `benchmarks/schema_parity.py` on a matching V030 disposable target. Its single catalog query checks relation kinds, RLS flags, column order, types, nullability, primary key membership and ordered foreign key pairs. It checks view column names only. It reads no application rows. Unrelated public extension tables are excluded. The surrounding QA command also exercises workflows with rollback and requires approval. The comparison does not verify policy expressions, indexes or function bodies.

## Historical ChartDB assets

The checked-in ERD assets are the ChartDB metadata snapshot, the ChartDB diagram export and `talentra_schema.sql`. The SQL bundle covers V001–V019 and includes shared lookup rows from V008. Use the approved migration runner for current installations.

The dictionary generator reads `talentra_chartdb.json` and `talentra_schema.sql`. These files are checked-in snapshots, not live Neon metadata. Regenerate them from the authoritative migration set when schema changes are accepted, then review the generated diagram and dictionary diffs.

## Known baseline gap

The ERD metadata and SQL bundle are stale relative to V020-V030. The migrations after V019 are not represented in the snapshot assets. The local `talentra_bench` ledger has been verified through V024; the ERD assets still need a separate refresh from the complete migration set before being treated as final schema documentation.

## Files

- `talentra_chartdb.json` — schema metadata consumed by the dictionary generator.
- `talentra_chartdb_diagram.json` — diagram export.
- `talentra_schema.sql` — checked-in SQL snapshot through V019.

