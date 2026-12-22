-- Exact-count and relationship checks for the deterministic large benchmark seed.
-- Supply candidate_count, job_count, and application_count with psql -v.
\if :{?candidate_count}
\else
\set candidate_count 1000000
\endif
\if :{?job_count}
\else
\set job_count 100000
\endif
\if :{?application_count}
\else
\set application_count 5000000
\endif

SELECT set_config('talentra.expected_candidates', :'candidate_count', false);
SELECT set_config('talentra.expected_jobs', :'job_count', false);
SELECT set_config('talentra.expected_applications', :'application_count', false);

DO $$
DECLARE
    expected_candidates bigint := current_setting('talentra.expected_candidates')::bigint;
    expected_jobs bigint := current_setting('talentra.expected_jobs')::bigint;
    expected_applications bigint := current_setting('talentra.expected_applications')::bigint;
    actual_candidates bigint;
    actual_jobs bigint;
    actual_applications bigint;
    distinct_applicants bigint;
    unassigned_jobs bigint;
    broken_links bigint;
    missing_history bigint;
BEGIN
    SELECT count(*) INTO actual_candidates
    FROM profile.candidate_profile cp
    JOIN identity.user_account ua ON ua.id = cp.user_account_id
    WHERE ua.email LIKE 'candidate+%@synthetic.talentra.invalid';

    SELECT count(*) INTO actual_jobs
    FROM recruitment.job_requirement
    WHERE public_id LIKE 'SCALE-JOB-%';

    SELECT count(*), count(DISTINCT a.candidate_profile_id)
      INTO actual_applications, distinct_applicants
    FROM recruitment.application a
    JOIN recruitment.job_requirement j
      ON j.id = a.job_requirement_id
     AND j.tenant_id = a.tenant_id
     AND j.public_id LIKE 'SCALE-JOB-%';

    SELECT count(*) INTO unassigned_jobs
    FROM recruitment.job_requirement j
    WHERE j.public_id LIKE 'SCALE-JOB-%'
      AND NOT EXISTS (
          SELECT 1 FROM recruitment.job_team_member tm
          WHERE tm.job_requirement_id = j.id
            AND tm.tenant_id = j.tenant_id
            AND tm.revoked_at IS NULL
      );

    SELECT count(*) INTO broken_links
    FROM recruitment.application a
    JOIN recruitment.job_requirement j ON j.id = a.job_requirement_id
    WHERE j.public_id LIKE 'SCALE-JOB-%'
      AND (j.tenant_id <> a.tenant_id OR NOT EXISTS (
          SELECT 1 FROM profile.candidate_profile cp
          WHERE cp.id = a.candidate_profile_id
      ));

    SELECT count(*) INTO missing_history
    FROM recruitment.application a
    JOIN recruitment.job_requirement j ON j.id = a.job_requirement_id
    WHERE j.public_id LIKE 'SCALE-JOB-%'
      AND NOT EXISTS (
          SELECT 1 FROM recruitment.application_status_event e
          WHERE e.application_id = a.id
      );

    IF actual_candidates <> expected_candidates THEN
        RAISE EXCEPTION 'Candidate profile count mismatch: expected %, got %', expected_candidates, actual_candidates;
    END IF;
    IF actual_jobs <> expected_jobs THEN
        RAISE EXCEPTION 'Job count mismatch: expected %, got %', expected_jobs, actual_jobs;
    END IF;
    IF actual_applications <> expected_applications THEN
        RAISE EXCEPTION 'Application count mismatch: expected %, got %', expected_applications, actual_applications;
    END IF;
    IF expected_applications > 0 AND distinct_applicants <> expected_candidates THEN
        RAISE EXCEPTION 'Expected every synthetic candidate to apply; distinct applicants % of %', distinct_applicants, expected_candidates;
    END IF;
    IF unassigned_jobs <> 0 OR broken_links <> 0 OR missing_history <> 0 THEN
        RAISE EXCEPTION 'Integrity failures: unassigned jobs %, broken application links %, missing status history %',
            unassigned_jobs, broken_links, missing_history;
    END IF;

    RAISE NOTICE 'Benchmark integrity passed: candidates %, jobs %, applications %; unique applicants %, unassigned jobs %, broken links %, missing history %',
        actual_candidates, actual_jobs, actual_applications, distinct_applicants,
        unassigned_jobs, broken_links, missing_history;
END
$$;
