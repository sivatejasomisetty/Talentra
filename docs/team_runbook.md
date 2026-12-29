# Talentra team runbook

One teammate owns the benchmark. Everyone else can work on separate branches and disposable demo databases while it loads. Git synchronizes code and reviewed evidence. PostgreSQL copies evolve independently. Never combine counts from different laptops.

## 1. Get the project and choose an owner

Use Git for Windows to clone the team repository from its private Git page. Open PowerShell in the clone. Before this guide is merged, check out the remote branch containing it. After merge start from updated main. Use a clean worktree.

~~~powershell
git fetch origin
git status --short
git rev-parse --short HEAD
git switch -c perf/finish-benchmark
python -m venv .venv
$py = ".\.venv\Scripts\python.exe"
& $py -m pip install "psycopg[binary]>=3,<4" pytest
& $py -m pytest tests/test_team_snapshot.py tests/test_archive_preflight.py tests/test_archive_audit.py -q
& $py scripts/team_snapshot.py restore --help
~~~

Use Python 3.11+ and confirm help lists `--new-local-benchmark`. Run each block one command at a time and stop on any error. Recreate PowerShell variables after reopening the terminal. The original export used repository revision b582867. Do not edit existing migrations or change the seed formula midway.

Use a fresh checkout for the transfer. The migration ledger compares file bytes, including line endings. The repository preserves the existing SQL files as committed. If an older Windows clone reports a checksum mismatch, compare against a fresh clone at the same revision and retain the original for investigation. Never normalize the migration files or rewrite the ledger.

## 2. Prepare the ingestion laptop

Only the designated owner runs sections 2–6. Use an approved, isolated PostgreSQL 18 installation on 127.0.0.1 port 5432, with pgcrypto and btree_gist available. Confirm the local administrator approves the target and role. Never point this workload at Neon, a shared cluster or a client database. Allow space for restored data, indexes, WAL, temporary files and another backup on the actual data volume. Plug in the laptop and prevent sleep.

1. Obtain the trusted `partial01` folder privately from the sender. Keep both files outside the clone. Get the archive SHA-256 through a second trusted channel. The digest covers the dump only.
2. Use the local administrator's private [PostgreSQL password file](https://www.postgresql.org/docs/18/libpq-pgpass.html) at `%APPDATA%\postgresql\pgpass.conf` for local user postgres, host 127.0.0.1, port 5432 and both database names postgres and talentra_bench. These tools use noninteractive authentication. Never send this file or save it in Git.
3. Adjust the two paths below to match the laptop. Use a fresh local cluster with no existing talentra_bench. If it exists, stop and choose another isolated installation. Never drop, overwrite or rename a teammate's database.

~~~powershell
$bin = "C:\Program Files\PostgreSQL\18\bin"
$folder = "D:\Talentra-transfer\partial01"
$digest = Read-Host "Sender's SHA-256"
$partial = @($folder, "--bin", $bin, "--sha256", $digest, "--partial-applications", "3100000")
& $py scripts/team_snapshot.py verify @partial
if ($LASTEXITCODE) { throw "Offline verification failed. Stop before restore." }
$admin = @("-X","-w","-h","127.0.0.1","-p","5432","-U","postgres","-d","postgres","-v","ON_ERROR_STOP=1")
& "$bin\psql.exe" @admin -c "SELECT version(), current_user, current_database(), inet_server_addr(), inet_server_port(); SELECT datname FROM pg_database WHERE datname='talentra_bench'; SELECT rolname,rolsuper,rolbypassrls FROM pg_roles WHERE rolname IN ('talentra_app','talentra_worker');"
~~~

Expect [offline verification](database_handoff.md#inspect-the-transfer-before-restoring) to confirm 3,100,000 consecutive application IDs, zero matching destination databases from the separate psql check and no privileged runtime roles. This archive references talentra_app. For each absent role only, have the approved local administrator run its command. These cluster roles are placeholders for restoring grants. Never weaken permissions to fix an error.

~~~powershell
& "$bin\createuser.exe" -w -h 127.0.0.1 -p 5432 -U postgres --no-login --no-superuser --no-createdb --no-createrole --no-inherit talentra_app
& "$bin\createuser.exe" -w -h 127.0.0.1 -p 5432 -U postgres --no-login --no-superuser --no-createdb --no-createrole --no-inherit talentra_worker
~~~

## 3. Restore once

~~~powershell
& $py scripts/team_snapshot.py restore @partial --new-local-benchmark
if ($LASTEXITCODE) { throw "Restore or validation failed. Do not start ingestion." }
~~~

Wait for both restore and validation times. Record them. For interactive restore only, `--prompt` can replace the password file. Other commands in this runbook still need local authentication. This creates a new talentra_bench and checks the 1M profiles, 100k jobs, 3.1M applications, relationships, history, migration ledger and table/RLS inventory. Zero final visibility grants are expected for this partial archive. If creation or validation fails, stop and preserve the failure for investigation. A failed restore may leave a database behind. Never run migrations or the initial seed over this copy.

## 4. Resume 38 batches

Open **Git Bash** at the repository root. Use a clean shell with no inherited PostgreSQL service or connection overrides. Adjust the client path if needed. The loader passes the database name to psql and uses the private password file.

~~~bash
export PATH="/c/Program Files/PostgreSQL/18/bin:$PATH"
export PGHOST=127.0.0.1 PGPORT=5432 PGUSER=postgres PGDATABASE=talentra_bench
psql -X -w -c 'SELECT current_database(), current_user, inet_server_addr(), inet_server_port();'
~~~

Confirm the approved local target, then run once. No other loaders or application writers should be running.

~~~bash
DATABASE_URL=talentra_bench CANDIDATES=1000000 JOBS=100000 APPLICATIONS=5000000 BATCH_SIZE=50000 START_AT=3100001 bash scripts/seed_benchmark_applications.sh
~~~

The preflight checks earlier deterministic IDs, jobs and profiles. It can take time. First range is 3,100,001–3,150,000. Last range is 4,950,001–5,000,000. A range announcement alone proves nothing. Wait for the final grants and ANALYZE steps and a successful exit.

**Interrupted again?** Confirm the previous process stopped. Rerun the same command from 3,100,001. Existing application IDs are skipped and grants tolerate repeats. Replaying may be slower but avoids guessing the next ID. If the prefix check fails, stop and investigate. Do not disable triggers, RLS or constraints.

## 5. Validate and publish evidence

In the same Git Bash shell run both checks. The integrity script defaults to the full target.

~~~bash
psql -X -w -v ON_ERROR_STOP=1 -f tests/benchmark_integrity.sql
psql -X -w -v ON_ERROR_STOP=1 -f benchmarks/row_counts.sql
~~~

Require 1M distinct applicants, 100k jobs, 5M applications, zero broken links, zero unassigned jobs and zero missing histories. Return to the original PowerShell window. Use a new output directory. Full export also requires the 1,000 expected visibility grants.

~~~powershell
& $py scripts/team_snapshot.py export D:/Talentra-transfer/full01 --bin $bin
& $py benchmarks/local_report.py --passfile --runs 5
Push-Location frontend
npm.cmd ci
npm.cmd run build
node analytics-check.mjs
Pop-Location
~~~

Keep the new dump and manifest private. Send the new digest separately. A second maintainer should follow the [full restore drill](database_handoff.md) and record recovery time. Never reuse the partial digest. The original 3.1M laptop remains unchanged.

Check all 12 timings and confirm the build reports 5M. Open /benchmark after starting Next.js. The homepage simulation uses a different dataset. Review the generated aggregate JSON for synthetic data only. The local report does not preserve full query plans. Follow the [benchmark methodology](benchmark_methodology.md) to capture plans and sizes, then summarize results in [benchmark results](benchmark_results.md). Keep raw plans private.

## 6. Divide the remaining work

Use [the detailed checklist](remaining_tasks.md) for acceptance criteria. Each owner starts a separate branch from the agreed base and records commands, expected and actual results, revision, environment and outstanding blockers in their PR.

| Owner and suggested branch | Deliverables |
|---|---|
| Scale · perf/finish-benchmark | Sections 2–5, Q05 before/after plans, latency distributions, recovery evidence and capacity estimates |
| Security · test/tenant-boundaries | On separate disposable QA databases, prove restricted-role access and denials, append-only grants, consent, overlap and concurrent capacity, wallet and licence limits |
| API and UI · feat/workspace-demo | [Team access](team_access.md), authenticated API integration tests, personal logins, role-specific journeys, analytics reconciliation and [Vercel preview](vercel_deployment.md) |
| Documentation · docs/submission-evidence | Dictionary, classification, ERD parity, compliance, organiser questions and [acceptance matrix](acceptance_matrix.csv) with dated proofs |
| Integrator | Review migrations, reconcile evidence, rehearse demo, coordinate production follow-up and merge approved changes |

Follow AGENTS.md for all database work. Use the approved migration workflow on disposable targets. Keep QA, benchmark and shared development separate. Production deployments and external integrations need their own approved configuration.

## 7. Push code and evidence for review

Run from the repository root. Substitute your branch's specific files. For the scale owner only, after reviewing the refreshed data and writing the report, use these commands.

~~~powershell
git status --short
git diff --stat
git add -- docs/benchmark_results.md frontend/app/benchmark/results.json
git diff --cached --name-only
git diff --cached --check
git diff --cached -- docs/benchmark_results.md
git commit -m "Record verified 5M benchmark and recovery evidence"
git push -u origin HEAD
~~~

Never stage a dump, manifest, .env, password file, connection details, raw local captures, customer data or node_modules. If a file was staged by mistake, use `git restore --staged -- path/to/file` before committing. Open a pull request into main, request review, and attach sanitized evidence. Resolve conflicts with the integrator. Never force-push shared work. Mark checklist items complete only after the evidence is reviewed.
