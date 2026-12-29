# Transfer the Talentra benchmark

**Continuing ingestion on a teammate's laptop?** Use the [fresh laptop runbook](team_runbook.md). The restore examples below create review copies. The loader and reports require a separate, fresh local `talentra_bench`.

## Choose what to share

For judges and teammates exploring the numbers, open the [deployed dashboard](vercel_deployment.md) at `/benchmark`, select a date range, source and status, then use **Copy view link**. Localhost links only work on your machine. Everyone sees the published synthetic snapshot. The numbers update on a new build. Keep customer data out of this public report.

For live hiring data, open the authenticated workspace, choose a section and copy its link. The link includes a workspace identifier and section. Each recipient signs in separately and sees their own authorized results. Use **Refresh data** for a new query.

For daily collaboration, appoint one team member to run the shared PostgreSQL instance on an always-on private host. Deploy FastAPI where it can reach that instance and point the Next.js deployment at FastAPI. Invite people with their own identity-provider accounts and workspace roles. Use the [access guide](team_access.md) for individual permissions. Keep owner and worker access with designated maintainers.

For a full handover, transfer the trusted database archive and repository revision once. Each independently restored copy diverges after restoration. Decide whose instance is authoritative before accepting changes. The steps below target an isolated local PostgreSQL instance on 127.0.0.1 port 5432. They do not publish anything.

## Prepare both machines

- Use the same repository revision, Python 3.11 or later, psycopg 3 and PostgreSQL client tools matching the server major version. Provide pgcrypto and btree_gist on the destination. Check available space for the archive, database, indexes, WAL and temporary files. Keep the archive outside Git.
- Use local PostgreSQL authentication through a private [libpq password file](https://www.postgresql.org/docs/18/libpq-pgpass.html) for the appropriate database names. For an interactive export or restore, append `--prompt` to enter the local password once. The script uses it for its own connection and passes it in the environment of the database clients for that action. Offline verification needs no password. Never transfer the password file. The default local maintenance role is postgres. Override it with `--user` when needed.
- On the receiving machine, have the administrator prepare roles referenced by the source grants, such as talentra_app and talentra_worker, with fresh local credentials or NOLOGIN until needed. A single database dump excludes cluster role definitions. The restore keeps ACLs and assigns ownership to the restoring role. Use a dedicated maintenance owner where possible. Review SECURITY DEFINER ownership, public execution permissions, database CONNECT privileges and runtime role restrictions before enabling the API. Never give the application the maintenance role.
- Treat every archive as private, even when seeded. Check for actual people, external identity mappings, sessions, audit payloads and integration events before distribution. Keep workers disconnected from real external services. Only restore an archive from a trusted sender.

## Hand off the interrupted run

Use this option only while the source has exactly 3,100,000 benchmark applications. Complete the preparation above and stop all writers. The sender runs this command.

~~~powershell
python scripts/team_snapshot.py export D:/Talentra-transfer/partial01 --prompt --bin D:/Downloads/postgres/bin --partial-applications 3100000
~~~

Transfer the completed folder and digest as described below. On the recipient machine, verify first and restore only after approval for the new local database.

~~~powershell
$digest = Read-Host 'SHA-256 supplied by sender'
python scripts/team_snapshot.py verify D:/Talentra-transfer/partial01 --bin D:/Downloads/postgres/bin --sha256 $digest --partial-applications 3100000
python scripts/team_snapshot.py restore D:/Talentra-transfer/partial01 --bin D:/Downloads/postgres/bin --sha256 $digest --partial-applications 3100000 --target talentra_restore_team01
~~~

This mode checks the exact count and records the observed grants. Final university visibility grants may be missing. Keep this copy labelled partial.

## Inspect the transfer before restoring

The [handoff view](https://talentraanalytics.vercel.app/evidence#handoff) shows the reviewed synthetic archive. On 29 December the offline check matched all 3,100,000 consecutive application IDs to the expected job, tenant and profile. The 510,831,834-byte file contained 99 tables, 70 with row security enabled, one with forced row security, and zero of the final 1,000 placement grants. It ends at V024. Run the V031 application against a separate current database.

Both `verify` and `restore` run the offline checks before any database connection. Allow time to read the archive and reconstruct the deterministic seed identifiers. The checks compare the sender's digest, file size, database name, PostgreSQL version, table names and row security flags, migration checksums, scale identifiers and placement grant count. They accept unordered application rows and reject gaps, wrong job mappings and duplicates. Keep the source files unchanged throughout the check. These checks are specific to the Talentra benchmark and its simple PostgreSQL custom archive format. A verified backup still needs an independent timed restore and application-role tests.

The **Continue load** planner uses the verified count and a chosen batch size. For `partial01`, the first batch at 50,000 is 3,100,001 through 3,150,000. The last is 4,950,001 through 5,000,000. Changing the slider never starts a loader or changes the restart point.

## Offline category check

To refresh the [aggregate handoff evidence](../frontend/app/evidence/handoff.json), add `--handoff` to the audit command below. This additionally runs the identifier checks and writes `benchmark-results/local-handoff.json` in place of the local category output. Compare the aggregate with the saved snapshot and the reviewed category file. Only copy the aggregate to `frontend/app/evidence/handoff.json` after review. Regenerate the scorecard and run release checks. Never commit the dump or manifest.

The 28 December review of `partial01` matched all 1,752 UTC day, source and current status counts in the [22 December report](../frontend/app/benchmark/results.json). Two scans produced the same [aggregate extract](../frontend/app/studio/archive.json). The archive contained 99 table data blocks and a migration ledger through V024. It predates the V031 demo. The scan used no database connection.

1. Have the receiving maintainer obtain the folder and verify the digest through a separate channel. Keep the archive, manifest and digest outside Git.
2. In a checkout with the corresponding benchmark report, run the command below. It streams the archive with `pg_restore` to a parser. It never executes the dump. Only use the team's trusted synthetic benchmark.

~~~powershell
$digest = Read-Host 'SHA-256 supplied by sender'
python scripts/audit_archive.py D:/Talentra-transfer/partial01 --bin D:/Downloads/postgres/bin --sha256 $digest
if ($LASTEXITCODE) { throw 'Archive verification failed. Ignore any earlier output.' }
$local = Get-Content -Raw benchmark-results/local-archive-qa.json | ConvertFrom-Json
$saved = Get-Content -Raw frontend/app/studio/archive.json | ConvertFrom-Json
if (($local | ConvertTo-Json -Depth 8 -Compress) -cne ($saved | ConvertTo-Json -Depth 8 -Compress)) { throw 'Category extract differs' }
~~~

3. On the published site, open **Job categories**. Choose **Job family**, **Marked joined**, **Feb 2026**, then **Software** and **Campus**. The selection and CSV should both show 685. Reset to see 3,100,000 applications from 1,000,000 distinct applicants across 100,000 jobs. All 31,000 joined statuses come from campus by construction. Never use this distribution to allocate a recruiting budget.
4. Restore on a separate approved destination to prove recoverability. Record elapsed time, integrity, runtime role restrictions and grant coverage. The offline check counts distinct applicants, verifies scale job ownership and compares table names and migration checksums. It does not test foreign keys, history completeness, restored RLS or API access. Keep the V024 archive separate from the V031 application until a migration plan has been reviewed and tested.

For a replacement benchmark, generate the matching `results.json` first. Review the new local aggregate, category mappings, seed assumptions and browser fixtures before replacing the published extract. Run `python scripts/scorecard.py` and `python scripts/verify_release.py`. The website withholds the category chart if the capture timestamps differ. Never publish an archive or row-level fields.

## Resume on the original laptop later

Only after approval to write, confirm the original local talentra_bench on port 5432 is idle, disk space is available, and the private DATABASE_URL is already set in Git Bash. Use a single loader. The preflight checks the earlier IDs and job and profile mappings. It may take several minutes and does not lock out other writers.

~~~bash
CANDIDATES=1000000 JOBS=100000 APPLICATIONS=5000000 BATCH_SIZE=50000 START_AT=3100001 bash scripts/seed_benchmark_applications.sh
~~~

This schedules 38 batches and then the grant step. If verification fails, investigate the discrepancy before continuing. After completion, regenerate the benchmark report, check counts and integrity, and rebuild the dashboard. Use the full transfer below for the finished dataset.

## Sender for the full benchmark

Wait for the loader to finish the last batch, visibility grants and ANALYZE with a successful exit. Freeze other writes for the cutover. In PowerShell from the repository root, choose a new folder on the spacious drive.

~~~powershell
git rev-parse HEAD
python scripts/team_snapshot.py export D:/Talentra-transfer/run01 --bin D:/Downloads/postgres/bin
~~~

The tool checks the 1M profiles, 100k jobs and 5M applications target, distinct applicants, job assignments, application relationships, history and 1,000 visibility grants. It uses one read-only PostgreSQL snapshot for checks and export. The custom archive includes schema, rows, sequences, indexes, routines, triggers and policies. Any database changes after the snapshot need a new transfer.

Send talentra.dump and manifest.json in a private encrypted transfer to a designated maintainer. Communicate the printed SHA-256 separately over a trusted channel along with the Git revision and PostgreSQL version. The digest checks the archive only. A failed export may leave a partial folder. Never distribute a partial folder.

## Recipient

Use the path to your own PostgreSQL tools. The first command performs the offline checks. Run the second only on your approved isolated instance with a new target name.

~~~powershell
$digest = Read-Host 'SHA-256 supplied by sender'
python scripts/team_snapshot.py verify D:/Talentra-transfer/run01 --bin D:/Downloads/postgres/bin --sha256 $digest
python scripts/team_snapshot.py restore D:/Talentra-transfer/run01 --bin D:/Downloads/postgres/bin --sha256 $digest --target talentra_restore_team01
~~~

The restore creates a new database using template0 and stops if it already exists. Data restoration runs in one transaction. A failure can leave an empty or unverified database. Investigate before choosing another name. Never overwrite the original.

Record the reported restore and validation times. Validation repeats the benchmark assertions and compares the migration ledger, table names and RLS flags. Review any version gap with the migration owner before applying new migrations. Rebuild planner statistics on the restored database before timing queries. Test positive and negative API access using the actual runtime role and approve the new host before changing team configuration. Keep the old source available for rollback until sign-off.

PostgreSQL references include [pg_dump](https://www.postgresql.org/docs/18/app-pgdump.html) and [pg_restore](https://www.postgresql.org/docs/18/app-pgrestore.html).
