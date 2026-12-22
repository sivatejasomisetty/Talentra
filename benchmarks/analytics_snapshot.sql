-- Export one JSON snapshot for the offline analytics dashboard.
-- Run against the local benchmark database with psql -X -q -t -A.
WITH scale_applications AS (
    SELECT a.id, a.candidate_profile_id, a.application_status_key, a.submitted_at,
           j.id AS job_id, j.city_name, j.job_category_key
    FROM recruitment.application a
    JOIN recruitment.job_requirement j
      ON j.id = a.job_requirement_id
     AND j.tenant_id = a.tenant_id
     AND j.public_id LIKE 'SCALE-JOB-%'
),
status_counts AS (
    SELECT split_part(application_status_key, '.', 2) AS label, count(*) AS value
    FROM scale_applications
    GROUP BY split_part(application_status_key, '.', 2)
),
monthly_counts AS (
    SELECT to_char(date_trunc('month', submitted_at), 'YYYY-MM') AS label,
           count(*) AS value
    FROM scale_applications
    GROUP BY date_trunc('month', submitted_at)
),
city_counts AS (
    SELECT city_name AS label, count(*) AS value
    FROM recruitment.job_requirement
    WHERE public_id LIKE 'SCALE-JOB-%'
    GROUP BY city_name
),
category_counts AS (
    SELECT split_part(job_category_key, '.', 2) AS label, count(*) AS value
    FROM recruitment.job_requirement
    WHERE public_id LIKE 'SCALE-JOB-%'
    GROUP BY split_part(job_category_key, '.', 2)
),
scale_app_metrics AS (
    SELECT count(*) AS applications,
           count(DISTINCT candidate_profile_id) AS applicants,
           count(*) FILTER (WHERE application_status_key = 'application_status.joined') AS joined
    FROM scale_applications
),
quality AS (
    SELECT
        (SELECT count(*)
         FROM recruitment.application a
         LEFT JOIN recruitment.job_requirement j
           ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
         LEFT JOIN profile.candidate_profile cp
           ON cp.id = a.candidate_profile_id
         WHERE a.id IN (SELECT id FROM scale_applications)
           AND (j.id IS NULL OR cp.id IS NULL)) AS broken_application_links,
        (SELECT count(*)
         FROM scale_applications sa
         WHERE NOT EXISTS (
             SELECT 1 FROM recruitment.application_status_event e
             WHERE e.application_id = sa.id
         )) AS applications_missing_status_history
)
SELECT jsonb_pretty(jsonb_build_object(
    'snapshot_at', clock_timestamp(),
    'scope', 'Deterministic synthetic benchmark rows only',
    'metrics', jsonb_build_object(
        'candidate_profiles', (
            SELECT count(*)
            FROM profile.candidate_profile cp
            JOIN identity.user_account ua ON ua.id = cp.user_account_id
            WHERE ua.email LIKE 'candidate+%@synthetic.talentra.invalid'
        ),
        'jobs', (
            SELECT count(*)
            FROM recruitment.job_requirement
            WHERE public_id LIKE 'SCALE-JOB-%'
        ),
        'applications', sam.applications,
        'unique_applicants', sam.applicants,
        'applications_per_job', round(sam.applications::numeric /
            NULLIF((SELECT count(*) FROM recruitment.job_requirement
                    WHERE public_id LIKE 'SCALE-JOB-%'), 0), 2),
        'joined_status_applications', sam.joined
    ),
    'application_status', COALESCE((
        SELECT jsonb_agg(jsonb_build_object('label', label, 'value', value) ORDER BY label)
        FROM status_counts
    ), '[]'::jsonb),
    'applications_by_month', COALESCE((
        SELECT jsonb_agg(jsonb_build_object('label', label, 'value', value) ORDER BY label)
        FROM monthly_counts
    ), '[]'::jsonb),
    'jobs_by_city', COALESCE((
        SELECT jsonb_agg(jsonb_build_object('label', label, 'value', value) ORDER BY value DESC, label)
        FROM city_counts
    ), '[]'::jsonb),
    'jobs_by_category', COALESCE((
        SELECT jsonb_agg(jsonb_build_object('label', label, 'value', value) ORDER BY value DESC, label)
        FROM category_counts
    ), '[]'::jsonb),
    'quality', jsonb_build_object(
        'applications_with_broken_links', quality.broken_application_links,
        'applications_missing_status_history', quality.applications_missing_status_history
    )
))
FROM scale_app_metrics sam
CROSS JOIN quality;
