-- V027, disposable demo database only. Run after seed/demo_seed.sql and
-- scripts/create_app_role.sql with psql -X -v ON_ERROR_STOP=1.
BEGIN;
SET LOCAL ROLE talentra_app;
DO $$
DECLARE
    student constant uuid := '00000000-0000-4000-8000-000000000007';
    officer constant uuid := '00000000-0000-4000-8000-000000000003';
    recruiter constant uuid := '00000000-0000-4000-8000-000000000005';
    university constant uuid := '00000000-0000-4000-8000-000000000101';
    employer constant uuid := '00000000-0000-4000-8000-000000000102';
    candidate constant uuid := '00000000-0000-4000-8000-000000000301';
    app constant uuid := '00000000-0000-4000-8000-000000000501';
    link record;
    expiry timestamptz;
BEGIN
    IF has_function_privilege(current_user,'campus.end_application_sharing(uuid,uuid)','EXECUTE')
       OR has_function_privilege(current_user,
              'recruitment.grant_application_visibility(uuid,uuid,text,timestamptz)','EXECUTE')
    THEN RAISE EXCEPTION 'Unscoped sharing helper exposed'; END IF;

    PERFORM security.set_request_context(student,NULL);
    SELECT * INTO STRICT link FROM campus.student_permissions() WHERE university_id=university;
    IF NOT link.affiliated OR NOT link.consent_active OR link.shared_applications<>1
    THEN RAISE EXCEPTION 'Initial student permission missing'; END IF;
    PERFORM security.set_request_context(student,employer);
    IF campus.revoke_placement_access(link.grant_id,link.granted_at) IS NOT NULL
    THEN RAISE EXCEPTION 'Wrong university accepted'; END IF;
    PERFORM security.set_request_context(officer,university);
    IF EXISTS (SELECT FROM campus.student_permissions())
       OR campus.revoke_placement_access(link.grant_id,link.granted_at) IS NOT NULL
       OR campus.share_application(app,7,link.grant_id,link.granted_at) IS NOT NULL
    THEN RAISE EXCEPTION 'Staff used another person''s consent'; END IF;
    IF NOT EXISTS (SELECT FROM recruitment.application WHERE id=app)
    THEN RAISE EXCEPTION 'Initial campus access missing'; END IF;

    PERFORM security.set_request_context(student,university);
    IF campus.revoke_placement_access(link.grant_id,link.granted_at-interval '1 second') IS NOT NULL
       OR campus.share_application(app,7,NULL,NULL) IS NOT NULL
       OR campus.share_application(app,365,link.grant_id,link.granted_at) IS NOT NULL
    THEN RAISE EXCEPTION 'Stale or invalid request accepted'; END IF;
    IF campus.revoke_placement_access(link.grant_id,link.granted_at) IS DISTINCT FROM 1::bigint
    THEN RAISE EXCEPTION 'Expected one revoked visibility grant'; END IF;
    IF campus.revoke_placement_access(link.grant_id,link.granted_at) IS NOT NULL
       OR campus.share_application(app,7,link.grant_id,link.granted_at) IS NOT NULL
    THEN RAISE EXCEPTION 'Replayed consent accepted'; END IF;
    PERFORM security.set_request_context(officer,university);
    IF EXISTS (SELECT FROM recruitment.application WHERE id=app)
    THEN RAISE EXCEPTION 'Application still visible after revocation'; END IF;
    PERFORM security.set_request_context(recruiter,employer);
    IF NOT EXISTS (SELECT FROM recruitment.application WHERE id=app)
    THEN RAISE EXCEPTION 'Revocation interfered with assigned recruiter'; END IF;

    PERFORM security.set_request_context(student,university);
    expiry := campus.share_application(app,30,NULL,NULL);
    IF expiry IS DISTINCT FROM now()+interval '720 hours'
    THEN RAISE EXCEPTION 'Renewal did not set expected expiry'; END IF;
    SELECT * INTO STRICT link FROM campus.student_permissions() WHERE university_id=university;
    IF link.shared_applications<>1 OR link.expires_at IS DISTINCT FROM expiry
    THEN RAISE EXCEPTION 'Renewal not reflected in student view'; END IF;
    PERFORM security.set_request_context(officer,university);
    IF NOT EXISTS (SELECT FROM recruitment.application WHERE id=app)
    THEN RAISE EXCEPTION 'Re-grant did not restore access'; END IF;
    PERFORM security.set_request_context(student,university);
    INSERT INTO profile.blocked_party(candidate_profile_id,blocked_user_account_id,created_by)
        VALUES(candidate,officer,student);
    PERFORM security.set_request_context(officer,university);
    IF EXISTS (SELECT FROM recruitment.application WHERE id=app)
    THEN RAISE EXCEPTION 'Block did not override both grants'; END IF;
END
$$;
ROLLBACK;
