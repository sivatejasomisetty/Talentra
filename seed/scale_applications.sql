-- Resumable application batch for the deterministic scale benchmark seed.
-- Required psql variables: candidate_count, job_count, application_start, application_end.
SET synchronous_commit=off;

INSERT INTO recruitment.application(
    id, tenant_id, job_requirement_id, candidate_profile_id, attempt_number,
    application_status_key, application_source_key, submitted_at, created_by, updated_by
)
SELECT md5('talentra-scale-application-' || n)::uuid,
       '10000000-0000-4000-8000-000000000101'::uuid,
       md5('talentra-scale-job-' ||
           (((((n - 1) / GREATEST(:'candidate_count'::bigint, 1)) * 7919) +
             (((n - 1) % GREATEST(:'candidate_count'::bigint, 1)) + 1) * 31) %
             GREATEST(:'job_count'::bigint, 1) + 1))::uuid,
       md5('talentra-scale-profile-' ||
           (((n - 1) % GREATEST(:'candidate_count'::bigint, 1)) + 1))::uuid,
       1,
       CASE n % 100
           WHEN 0 THEN 'application_status.joined'
           WHEN 1 THEN 'application_status.rejected'
           WHEN 2 THEN 'application_status.withdrawn'
           WHEN 3 THEN 'application_status.offered'
           WHEN 4 THEN 'application_status.interview'
           WHEN 5 THEN 'application_status.shortlisted'
           WHEN 6 THEN 'application_status.screening'
           ELSE 'application_status.applied'
       END,
       CASE n % 5
           WHEN 0 THEN 'application_source.campus'
           WHEN 1 THEN 'application_source.direct'
           WHEN 2 THEN 'application_source.referral'
           WHEN 3 THEN 'application_source.recruiter'
           ELSE 'application_source.consultant'
       END,
       now() - ((n % 365)::text || ' days')::interval,
       '10000000-0000-4000-8000-000000000001'::uuid,
       '10000000-0000-4000-8000-000000000001'::uuid
FROM generate_series(:'application_start'::bigint, :'application_end'::bigint) AS n
ON CONFLICT(id) DO NOTHING;
