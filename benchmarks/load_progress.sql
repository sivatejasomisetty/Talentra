-- For the default 5M application run with 50k batches only.
-- Probe deterministic primary keys. Existing rows from a previous run also count.
-- Run from the repo root in a separate psql session with visibility of the scale rows.
\set ON_ERROR_STOP on
BEGIN READ ONLY;
SET LOCAL statement_timeout = '10s';
SET LOCAL lock_timeout = '1s';
WITH markers AS (
    SELECT n, EXISTS (
        SELECT 1 FROM recruitment.application a
        WHERE a.id = md5('talentra-scale-application-' || n)::uuid
          AND a.tenant_id = '10000000-0000-4000-8000-000000000101'::uuid
    ) AS visible
    FROM generate_series(50000, 5000000, 50000) AS batches(n)
)
SELECT current_database() AS database_name, now() AS checked_at,
       count(*) FILTER (WHERE visible) AS visible_endpoints_of_100,
       max(n) FILTER (WHERE visible) AS highest_visible_endpoint,
       min(n) FILTER (WHERE NOT visible) AS first_unseen_endpoint
FROM markers;
COMMIT;
