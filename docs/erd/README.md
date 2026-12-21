# ERD and schema snapshot

The checked-in ERD assets are the ChartDB metadata snapshot, the ChartDB diagram export, and `talentra_schema.sql`. The checked-in SQL bundle covers migrations V001-V019, includes shared lookup rows from V008, and is intended for a fresh disposable database, not an already-migrated branch. The repository migration directory currently continues through V024.

The dictionary generator reads `talentra_chartdb.json` and `talentra_schema.sql`. These files are checked-in snapshots, not live Neon metadata. Regenerate them from the authoritative migration set when schema changes are accepted, then review the generated diagram and dictionary diffs.

## Known baseline gap

The ERD metadata and SQL bundle are stale relative to V020-V024. The migrations after V019 are not represented in the snapshot assets. The local `talentra_bench` ledger has been verified through V024; the ERD assets still need a separate refresh from the complete migration set before being treated as final schema documentation.

## Files

- `talentra_chartdb.json` — schema metadata consumed by the dictionary generator.
- `talentra_chartdb_diagram.json` — diagram export.
- `talentra_schema.sql` — checked-in SQL snapshot through V019.

