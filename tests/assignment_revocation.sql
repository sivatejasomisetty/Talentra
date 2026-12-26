-- Disposable QA only. The same application must disappear after each access path is revoked.
BEGIN;
SET LOCAL ROLE talentra_app;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000005','00000000-0000-4000-8000-000000000102');
DO $$
BEGIN
 IF NOT row_security_active('recruitment.application') OR NOT EXISTS (
 SELECT FROM recruitment.application WHERE id='00000000-0000-4000-8000-000000000501')
 THEN RAISE EXCEPTION 'Expected assigned recruiter to see demo application under RLS'; END IF;
END $$;
RESET ROLE;
UPDATE recruitment.job_team_member SET revoked_at=clock_timestamp(),
 revoked_by='00000000-0000-4000-8000-000000000004'
 WHERE job_requirement_id='00000000-0000-4000-8000-000000000401'
 AND user_account_id='00000000-0000-4000-8000-000000000005' AND revoked_at IS NULL;
SET LOCAL ROLE talentra_app;
DO $$
BEGIN
 IF EXISTS (SELECT FROM recruitment.application WHERE id='00000000-0000-4000-8000-000000000501')
 THEN RAISE EXCEPTION 'Revoked recruiter can still read application'; END IF;
END $$;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000101');
DO $$
BEGIN
 IF NOT EXISTS (SELECT FROM recruitment.application WHERE id='00000000-0000-4000-8000-000000000501')
 THEN RAISE EXCEPTION 'Placement officer missing granted application'; END IF;
END $$;
RESET ROLE;
UPDATE recruitment.application_visibility_grant SET revoked_at=clock_timestamp()
 WHERE application_id='00000000-0000-4000-8000-000000000501'
 AND tenant_id='00000000-0000-4000-8000-000000000101' AND revoked_at IS NULL;
SET LOCAL ROLE talentra_app;
DO $$
BEGIN
 IF EXISTS (SELECT FROM recruitment.application WHERE id='00000000-0000-4000-8000-000000000501')
 THEN RAISE EXCEPTION 'Placement officer can still read revoked application'; END IF;
END $$;
ROLLBACK;
