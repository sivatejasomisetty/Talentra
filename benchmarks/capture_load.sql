-- Run in an idle, separate local psql session. No writes to PostgreSQL.
\unset receipt
\unset local_benchmark
SELECT current_database() = 'talentra_bench'
   AND inet_server_addr() IN ('127.0.0.1'::inet, '::1'::inet)
   AND inet_server_port() = 5432 AS local_benchmark
\gset
\if :local_benchmark
BEGIN READ ONLY;
SET LOCAL statement_timeout = '10s';
SET LOCAL lock_timeout = '1s';
WITH inserts AS MATERIALIZED (
    SELECT query_start, wait_event_type, wait_event,
           cardinality(pg_blocking_pids(pid)) AS blockers
    FROM pg_stat_activity
    WHERE datname=current_database() AND pid<>pg_backend_pid()
      AND state='active' AND query ILIKE '%INSERT INTO recruitment.application(%'
), markers AS (
    SELECT n, EXISTS (
        SELECT 1 FROM recruitment.application a
        WHERE a.id = md5('talentra-scale-application-' || n)::uuid
          AND a.tenant_id = '10000000-0000-4000-8000-000000000101'::uuid
    ) AS visible
    FROM generate_series(50000, 5000000, 50000) AS batches(n)
)
SELECT json_build_object(
  'source', current_database(), 'checked', now(),
  'bytes', pg_database_size(current_database()),
  'markers', string_agg(visible::int::text, '' ORDER BY n),
  'active', EXISTS(SELECT 1 FROM inserts),
  'inserts', (SELECT count(*) FROM inserts),
  'blocked', EXISTS(SELECT 1 FROM inserts WHERE blockers>0),
  'wait', (SELECT wait_event_type || '/' || wait_event FROM inserts ORDER BY query_start LIMIT 1),
  'seconds', (SELECT floor(extract(epoch FROM now()-min(query_start)))::bigint FROM inserts)
) AS receipt FROM markers
\gset
ROLLBACK;
\if :{?receipt}
\echo :receipt
\o D:/Downloads/Talentra/benchmarks/local-load.json
\qecho :receipt
\o
\unset receipt
\else
\echo Capture failed. Discard earlier capture files.
\endif
\else
\echo Skipped. Use local talentra_bench on port 5432.
\endif
\unset local_benchmark
