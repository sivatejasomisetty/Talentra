-- Run after scripts/create_app_role.sql and demo_seed.sql. Execute as a DB owner that can SET ROLE talentra_app.
-- Expected: candidate sees published jobs in the employer tenant and their own application only;
-- recruiter sees assigned job(s); university TPO sees only explicitly granted application rows.
BEGIN;
SET LOCAL ROLE talentra_app;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000007','00000000-0000-4000-8000-000000000102');
SELECT 'candidate_published_jobs' AS test, count(*) AS visible_rows FROM recruitment.job_requirement;
SELECT 'candidate_own_applications' AS test, count(*) AS visible_rows FROM recruitment.application;
ROLLBACK;

BEGIN;
SET LOCAL ROLE talentra_app;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000005','00000000-0000-4000-8000-000000000102');
SELECT 'recruiter_assigned_jobs' AS test, count(*) AS visible_rows FROM recruitment.job_requirement;
SELECT 'recruiter_applications_for_assigned_jobs' AS test, count(*) AS visible_rows FROM recruitment.application;
ROLLBACK;

BEGIN;
SET LOCAL ROLE talentra_app;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000101');
SELECT 'tpo_granted_applications' AS test, count(*) AS visible_rows FROM recruitment.application;
SELECT 'tpo_granted_candidates' AS test, count(*) AS visible_rows FROM profile.candidate_profile;
ROLLBACK;
