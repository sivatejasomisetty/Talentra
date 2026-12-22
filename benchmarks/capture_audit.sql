-- After the loader exits only. Full read-only scans can take several minutes.
\unset receipt
\unset local_benchmark
SELECT current_database() = 'talentra_bench'
   AND inet_server_addr() IN ('127.0.0.1'::inet, '::1'::inet)
   AND inet_server_port() = 5432 AS local_benchmark
\gset
\if :local_benchmark
BEGIN READ ONLY;
SET LOCAL statement_timeout = '15min';
SET LOCAL lock_timeout = '1s';
SET LOCAL max_parallel_workers_per_gather = 1;
WITH jobs AS MATERIALIZED (
    SELECT id, tenant_id FROM recruitment.job_requirement WHERE public_id LIKE 'SCALE-JOB-%'
), candidates AS MATERIALIZED (
    SELECT cp.id FROM profile.candidate_profile cp
    JOIN identity.user_account u ON u.id = cp.user_account_id
    WHERE u.email LIKE 'candidate+%@synthetic.talentra.invalid'
), checks AS (
    SELECT count(*) AS applications,
           count(DISTINCT c.id) AS applicants,
           count(*) FILTER (WHERE c.id IS NULL OR j.tenant_id <> a.tenant_id) AS broken,
           count(*) FILTER (WHERE NOT EXISTS (
               SELECT 1 FROM recruitment.application_status_event e
               WHERE e.application_id = a.id
           )) AS missing
    FROM recruitment.application a
    JOIN jobs j ON j.id = a.job_requirement_id
    LEFT JOIN candidates c ON c.id = a.candidate_profile_id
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
  'audit', json_build_object(
      'profiles', (SELECT count(*) FROM candidates),
      'jobs', (SELECT count(*) FROM jobs),
      'applications', (SELECT applications FROM checks),
      'applicants', (SELECT applicants FROM checks),
      'broken', (SELECT broken FROM checks),
      'missing', (SELECT missing FROM checks),
      'unassigned', (SELECT count(*) FROM jobs j WHERE NOT EXISTS (
          SELECT 1 FROM recruitment.job_team_member m
          WHERE m.job_requirement_id=j.id AND m.tenant_id=j.tenant_id AND m.revoked_at IS NULL
      ))
  ),
  'bytes', pg_database_size(current_database()),
  'markers', string_agg(visible::int::text, '' ORDER BY n),
  'active', EXISTS(SELECT 1 FROM pg_stat_activity
                   WHERE datname=current_database() AND pid<>pg_backend_pid()
                     AND state='active' AND query ILIKE '%INSERT INTO recruitment.application(%')
) AS receipt FROM markers
\gset
ROLLBACK;
\if :{?receipt}
\echo :receipt
\o D:/Downloads/Talentra/benchmarks/local-audit.json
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
