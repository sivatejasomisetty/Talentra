# Transfer the full Talentra benchmark

For daily collaboration, appoint one team member to run the shared PostgreSQL instance on an always-on private host. Deploy FastAPI where it can reach that instance and point the Next.js deployment at FastAPI. Invite people with their own identity-provider accounts and workspace roles. Use the [access guide](team_access.md) for individual permissions. Keep owner and worker access with designated maintainers.

For a full handover, transfer the trusted database archive and repository revision once. Each independently restored copy diverges after restoration. Decide whose instance is authoritative before accepting changes. The steps below target an isolated local PostgreSQL instance on 127.0.0.1 port 5432. They do not publish anything.

## Prepare both machines

- Use the same repository revision, Python 3.11 or later, psycopg 3 and PostgreSQL client tools matching the server major version. Provide pgcrypto and btree_gist on the destination. Check available space for the archive, database, indexes, WAL and temporary files. Keep the archive outside Git.
- Use local PostgreSQL authentication through a private [libpq password file](https://www.postgresql.org/docs/18/libpq-pgpass.html) for the appropriate database names. The transfer commands run without password prompts. A signed-in psql window cannot authenticate another process. Never transfer that file. The default local maintenance role is postgres. Override it with --user when needed.
- On the receiving machine, have the administrator prepare roles referenced by the source grants, such as talentra_app and talentra_worker, with fresh local credentials or NOLOGIN until needed. A single database dump excludes cluster role definitions. The restore keeps ACLs and assigns ownership to the restoring role. Use a dedicated maintenance owner where possible. Review SECURITY DEFINER ownership, public execution permissions, database CONNECT privileges and runtime role restrictions before enabling the API. Never give the application the maintenance role.
- Treat every archive as private, even when seeded. Check for actual people, external identity mappings, sessions, audit payloads and integration events before distribution. Keep workers disconnected from real external services. Only restore an archive from a trusted sender.

## Sender

Wait for the loader to finish the last batch, visibility grants and ANALYZE with a successful exit. Freeze other writes for the cutover. In PowerShell from the repository root, choose a new folder on the spacious drive.

~~~powershell
git rev-parse HEAD
python scripts/team_snapshot.py export D:/Talentra-transfer/run01 --bin D:/Downloads/postgres/bin
~~~

The tool checks the 1M profiles, 100k jobs and 5M applications target, distinct applicants, job assignments, application relationships, history and 1,000 visibility grants. It uses one read-only PostgreSQL snapshot for checks and export. The custom archive includes schema, rows, sequences, indexes, routines, triggers and policies. Any database changes after the snapshot need a new transfer.

Send talentra.dump and manifest.json in a private encrypted transfer to a designated maintainer. Communicate the printed SHA-256 separately over a trusted channel along with the Git revision and PostgreSQL version. The digest checks the archive only. A failed export may leave a partial folder. Never distribute a partial folder.

## Recipient

Use the path to your own PostgreSQL tools. The first command only checks the digest and archive listing. Run the second only on your approved isolated instance with a new target name.

~~~powershell
$digest = Read-Host 'SHA-256 supplied by sender'
python scripts/team_snapshot.py verify D:/Talentra-transfer/run01 --bin D:/Downloads/postgres/bin --sha256 $digest
python scripts/team_snapshot.py restore D:/Talentra-transfer/run01 --bin D:/Downloads/postgres/bin --sha256 $digest --target talentra_restore_team01
~~~

The restore creates a new database using template0 and stops if it already exists. Data restoration runs in one transaction. A failure can leave an empty or unverified database. Investigate before choosing another name. Never overwrite the original.

Record the reported restore and validation times. Validation repeats the benchmark assertions and compares the migration ledger, table names and RLS flags. Review any version gap with the migration owner before applying new migrations. Rebuild planner statistics on the restored database before timing queries. Test positive and negative API access using the actual runtime role and approve the new host before changing team configuration. Keep the old source available for rollback until sign-off.

PostgreSQL references include [pg_dump](https://www.postgresql.org/docs/18/app-pgdump.html) and [pg_restore](https://www.postgresql.org/docs/18/app-pgrestore.html).
