-- Explicit opt-in for a partial local run. Use an idle database and one writer.
\set ON_ERROR_STOP on
BEGIN READ ONLY;
SET LOCAL statement_timeout='15min';
SET LOCAL lock_timeout='2s';
SELECT current_database()='talentra_bench'
   AND inet_server_addr() IN ('127.0.0.1'::inet,'::1'::inet)
   AND inet_server_port()=5432
   AND NOT EXISTS (SELECT FROM pg_stat_activity WHERE datname=current_database()
       AND pid<>pg_backend_pid() AND state='active' AND query ILIKE '%INSERT INTO recruitment.application(%')
   AS ready
\gset
\if :ready
SELECT NOT EXISTS (
    SELECT FROM generate_series(1, :'first'::int-1) n
    WHERE NOT EXISTS (
      SELECT FROM recruitment.application a
      WHERE a.id=md5('talentra-scale-application-' || n)::uuid
        AND a.tenant_id='10000000-0000-4000-8000-000000000101'
        AND a.candidate_profile_id=md5('talentra-scale-profile-' || ((n-1)%1000000+1))::uuid
        AND a.job_requirement_id=md5('talentra-scale-job-' ||
             ((((n-1)/1000000)*7919+((n-1)%1000000+1)*31)%100000+1))::uuid
    )
) AS complete
\gset
\if :complete
\echo Confirmed the requested prefix.
\else
DO $$ BEGIN RAISE EXCEPTION 'Missing or inconsistent earlier application. Resume cancelled.'; END $$;
\endif
\else
DO $$ BEGIN RAISE EXCEPTION 'Requires idle local talentra_bench. Resume cancelled.'; END $$;
\endif
ROLLBACK;
