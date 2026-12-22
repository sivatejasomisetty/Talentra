-- In a separate idle psql session. Export only aggregate cells, including partial loads.
\unset pulse
\unset pulse_local
SELECT current_database()='talentra_bench'
   AND inet_server_addr() IN ('127.0.0.1'::inet,'::1'::inet)
   AND inet_server_port()=5432 AS pulse_local
\gset
\if :pulse_local
BEGIN READ ONLY;
SET LOCAL statement_timeout = '5min';
SET LOCAL lock_timeout = '2s';
SET LOCAL max_parallel_workers_per_gather = 1;
SET LOCAL TIME ZONE 'UTC';
SET LOCAL row_security = off;
WITH jobs AS MATERIALIZED (
  SELECT id,tenant_id FROM recruitment.job_requirement
  WHERE public_id LIKE 'SCALE-JOB-%'
    AND tenant_id='10000000-0000-4000-8000-000000000101'
), cells AS (
  SELECT a.submitted_at::date AS day,
         split_part(a.application_source_key,'.',2) AS source,
         split_part(a.application_status_key,'.',2) AS status,
         count(*) AS n
  FROM recruitment.application a JOIN jobs j
    ON j.id=a.job_requirement_id AND j.tenant_id=a.tenant_id
  GROUP BY 1,2,3
)
SELECT json_build_object('kind','talentra-scale-v1','at',now(),
  'jobs',(SELECT count(*) FROM jobs),
  'total',coalesce(sum(n),0),
  'cells',coalesce(json_agg(json_build_array(day,source,status,n) ORDER BY day,source,status),'[]'::json)
) AS pulse FROM cells
\gset
ROLLBACK;
\if :{?pulse}
\o D:/Downloads/Talentra/benchmarks/local-pulse.json
\qecho :pulse
\o
\unset pulse
\echo Aggregate capture written. Check the timestamp in the report.
\else
\echo Capture failed. A previous file may still exist.
\endif
\else
\echo Use local talentra_bench on port 5432.
\endif
\unset pulse_local
