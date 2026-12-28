# Schema explorer and ERD

## Website

The schema explorer at `/studio?view=schema` uses the migration runner's ledger definition and ordered SQL through V031. Its offline model includes 105 migration tables, the ledger, five views and 309 foreign keys. Row security is declared on 77 tables. A runtime role's effective access still depends on grants, active policies and the authenticated request context.

Run these commands from the repository root in a development environment.

```sh
python -m pip install "pglast==8.9"
python scripts/studio_schema.py
python scripts/studio_schema.py --check
node --test frontend/schema.test.mjs
```

The generator parses SQL without connecting to PostgreSQL. Review generated metadata before publishing. The output includes field names, table field types, nullability, primary and foreign keys, declared row security and introduction versions. Views show projected names only. Update the parser and tests when adding new forms of DDL, especially dynamic SQL. CI checks reproducibility. A catalog comparison on an approved migrated database remains necessary to verify deployed state.

Each arrow points from referencing columns to referenced columns in the same order. The shortest path can traverse either way. Shared lookup, tenant and account references receive lower priority when breaking ties. Foreign keys describe structural relationships. They cannot establish which users may read the records. The **Campus access** example needs an active grant and the relevant access checks.

The [QA workflow](../gate_review.md#quick-role-verification) runs `benchmarks/schema_parity.py` on a V030 or V031 disposable target with the same structural model. Its single catalog query checks relation kinds, RLS flags, column order, types, nullability, primary key membership and ordered foreign key pairs. It checks view column names only. It reads no application rows. Unrelated public extension tables are excluded. The surrounding QA command also exercises workflows with rollback and requires approval. The comparison does not verify policy expressions, indexes or function bodies.

## Diagram and dictionary

Run these commands after regenerating Studio.

```sh
python scripts/chart_diagram.py
python scripts/generate_data_dictionary.py
python -m pytest -q tests/test_documentation.py
node backend/tests/dictionary.cjs
```

Use `--check` on either Python generator to compare the output with Git. The browser check requires backend npm dependencies and Chrome.

- [ChartDB diagram](talentra_chartdb_diagram.json) uses the existing repository export format. Import as a new diagram for review. It contains 111 relations and 343 field pairs for 309 constraints. ChartDB arrows start at the referenced parent. Studio lists child columns first. Composite key fields are paired by position.
- The [HTML](../data_dictionary.html) and [Markdown](../data_dictionary.md) dictionaries describe the same fields. The HTML includes conditional, expression and exclusion index details that a simple list of column IDs cannot fully express in ChartDB. A partial unique index does not make a field globally unique. A view's projected type is inferred from its SQL. A view does not declare column nullability constraints.
- Generation uses no database rows. Counts represent declared objects. A separately hosted diagram will only change after a reviewed import. Validate any import in a new workspace and compare the application-to-job tenant keys before replacing an existing diagram.

## Historical sources

The original `talentra_chartdb.json`, `talentradb.svg` and `talentra_schema.sql` are retained for reference. The original SQL covers V001 through V019. The historical metadata includes Cartesian pairings for some composite foreign keys. Current generators use the migration files and runner directly. Use the team's approved migration runner for installations.
