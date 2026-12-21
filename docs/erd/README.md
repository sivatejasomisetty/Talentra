# ERD and schema snapshot

The checked-in ERD assets are the ChartDB metadata snapshot, the ChartDB diagram export, and `talentra_schema.sql`. The full SQL bundle is generated from all checked-in migrations V001-V019; it is not a V003-only diagram. It includes the shared lookup rows from V008 and is intended for a fresh disposable database, not an already-migrated branch.

The dictionary generator reads `talentra_chartdb.json` and `talentra_schema.sql`. These files are checked-in snapshots, not live Neon metadata. Regenerate them from the authoritative migration set when schema changes are accepted, then review the generated diagram and dictionary diffs.

## Known baseline gap

This checkout has no V020 migration, while the supplied pending-task note refers to V020 behavior. The intended shared Neon branch has not been inspected for this report. Compare its `public.tal_schema_migration` rows with the repository and obtain any missing migration source before using these ERD assets as the branch's final schema.

## Files

- `talentra_chartdb.json` — schema metadata consumed by the dictionary generator.
- `talentra_chartdb_diagram.json` — diagram export.
- `talentra_schema.sql` — checked-in SQL snapshot through V019.

