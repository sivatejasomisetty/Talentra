-- Run only in a separate idle local psql session. One immediate sample and ten follow-ups.
-- Ctrl+C during the sleep ends the watch when ON_ERROR_STOP is enabled.
\set prior_stop :ON_ERROR_STOP
\set ON_ERROR_STOP on
SELECT current_database()='talentra_bench' AND inet_server_addr() IN ('127.0.0.1'::inet,'::1'::inet)
  AND inet_server_port()=5432 AS monitor_local
\gset
\if :monitor_local
\ir capture_load.sql
SELECT pg_sleep(60);
\ir capture_load.sql
SELECT pg_sleep(60);
\ir capture_load.sql
SELECT pg_sleep(60);
\ir capture_load.sql
SELECT pg_sleep(60);
\ir capture_load.sql
SELECT pg_sleep(60);
\ir capture_load.sql
SELECT pg_sleep(60);
\ir capture_load.sql
SELECT pg_sleep(60);
\ir capture_load.sql
SELECT pg_sleep(60);
\ir capture_load.sql
SELECT pg_sleep(60);
\ir capture_load.sql
SELECT pg_sleep(60);
\ir capture_load.sql
\echo Watch finished.
\else
\echo Skipped. Use a separate local talentra_bench session.
\endif
\set ON_ERROR_STOP :prior_stop
\unset prior_stop
\unset monitor_local
