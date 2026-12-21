-- Requires V022, create_app_role.sql, and seed/demo_seed.sql.
-- Run as the database owner on a disposable database; all fixture changes roll back.
BEGIN;

DO $$
DECLARE
    v_department_id uuid := '00000000-0000-4000-8000-000000000910';
    v_program_id uuid := '00000000-0000-4000-8000-000000000911';
    v_batch_id uuid := '00000000-0000-4000-8000-000000000912';
    v_drive_id uuid := '00000000-0000-4000-8000-000000000913';
    v_eligibility_id uuid := '00000000-0000-4000-8000-000000000914';
    v_affiliation_id uuid;
    v_grant_id uuid;
BEGIN
    INSERT INTO campus.placement_drive(
        id, tenant_id, drive_code, title, job_requirement_id, job_owner_tenant_id,
        min_cgpa, max_active_backlogs
    ) VALUES (
        v_drive_id,
        '00000000-0000-4000-8000-000000000101',
        'TEST-CROSS-TENANT-DRIVE',
        'Cross-tenant job ownership test',
        '00000000-0000-4000-8000-000000000401',
        '00000000-0000-4000-8000-000000000102',
        7.50,
        2
    );

    BEGIN
        INSERT INTO campus.placement_drive(
            tenant_id, drive_code, title, job_requirement_id, job_owner_tenant_id
        ) VALUES (
            '00000000-0000-4000-8000-000000000101',
            'TEST-WRONG-JOB-OWNER',
            'Invalid job-owner relationship',
            '00000000-0000-4000-8000-000000000401',
            '00000000-0000-4000-8000-000000000101'
        );
        RAISE EXCEPTION 'Expected mismatched job-owner tenant to fail';
    EXCEPTION WHEN foreign_key_violation THEN
        NULL;
    END;

    INSERT INTO campus.academic_department(
        id, tenant_id, organisation_id, code, name
    ) VALUES (
        v_department_id,
        '00000000-0000-4000-8000-000000000101',
        '00000000-0000-4000-8000-000000000201',
        'TEST-CSE',
        'Computer Science and Engineering'
    );

    INSERT INTO campus.academic_program(
        id, tenant_id, department_id, code, name, degree_level, duration_years
    ) VALUES (
        v_program_id,
        '00000000-0000-4000-8000-000000000101',
        v_department_id,
        'TEST-BTECH-CSE',
        'B.Tech Computer Science and Engineering',
        'UG',
        4
    );

    INSERT INTO campus.academic_batch(
        id, tenant_id, program_id, batch_label, start_year, graduation_year
    ) VALUES (
        v_batch_id,
        '00000000-0000-4000-8000-000000000101',
        v_program_id,
        'CSE 2026 test cohort',
        2022,
        2026
    );

    SELECT id INTO STRICT v_affiliation_id
    FROM profile.candidate_tenant_affiliation
    WHERE tenant_id = '00000000-0000-4000-8000-000000000101'
      AND candidate_profile_id = '00000000-0000-4000-8000-000000000301'
      AND affiliation_status_key = 'affiliation_status.active';

    SELECT id INTO v_grant_id
    FROM profile.candidate_access_grant
    WHERE tenant_id = '00000000-0000-4000-8000-000000000101'
      AND candidate_profile_id = '00000000-0000-4000-8000-000000000301'
      AND purpose_key = 'grant_purpose.placement_support'
      AND revoked_at IS NULL
      AND (expires_at IS NULL OR expires_at > now())
    ORDER BY granted_at DESC, id
    LIMIT 1;

    UPDATE profile.candidate_tenant_affiliation
    SET affiliation_status_key = 'affiliation_status.withdrawn'
    WHERE id = v_affiliation_id;
    BEGIN
        INSERT INTO campus.placement_eligibility(
            tenant_id, placement_drive_id, academic_batch_id, candidate_profile_id,
            candidate_tenant_affiliation_id, candidate_access_grant_id
        ) VALUES (
            '00000000-0000-4000-8000-000000000101',
            v_drive_id,
            v_batch_id,
            '00000000-0000-4000-8000-000000000301',
            v_affiliation_id,
            v_grant_id
        );
        RAISE EXCEPTION 'Expected inactive affiliation to fail';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;
    UPDATE profile.candidate_tenant_affiliation
    SET affiliation_status_key = 'affiliation_status.active'
    WHERE id = v_affiliation_id;

    UPDATE profile.candidate_access_grant
    SET purpose_key = 'grant_purpose.sourcing'
    WHERE id = v_grant_id;
    BEGIN
        INSERT INTO campus.placement_eligibility(
            tenant_id, placement_drive_id, academic_batch_id, candidate_profile_id,
            candidate_tenant_affiliation_id, candidate_access_grant_id
        ) VALUES (
            '00000000-0000-4000-8000-000000000101',
            v_drive_id,
            v_batch_id,
            '00000000-0000-4000-8000-000000000301',
            v_affiliation_id,
            v_grant_id
        );
        RAISE EXCEPTION 'Expected unrelated consent purpose to fail';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;
    UPDATE profile.candidate_access_grant
    SET purpose_key = 'grant_purpose.placement_support'
    WHERE id = v_grant_id;

    INSERT INTO campus.placement_eligibility(
        id, tenant_id, placement_drive_id, academic_batch_id, candidate_profile_id,
        candidate_tenant_affiliation_id, candidate_access_grant_id, cgpa, active_backlogs
    ) VALUES (
        v_eligibility_id,
        '00000000-0000-4000-8000-000000000101',
        v_drive_id,
        v_batch_id,
        '00000000-0000-4000-8000-000000000301',
        v_affiliation_id,
        v_grant_id,
        8.20,
        1
    );

    BEGIN
        INSERT INTO campus.placement_eligibility(
            tenant_id, placement_drive_id, academic_batch_id, candidate_profile_id,
            candidate_tenant_affiliation_id, candidate_access_grant_id,
            cgpa, active_backlogs, eligibility_status
        ) VALUES (
            '00000000-0000-4000-8000-000000000101',
            v_drive_id,
            v_batch_id,
            '00000000-0000-4000-8000-000000000301',
            v_affiliation_id,
            v_grant_id,
            7.49,
            1,
            'eligible'
        );
        RAISE EXCEPTION 'Expected below-cutoff CGPA to fail';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;

    BEGIN
        INSERT INTO campus.placement_eligibility(
            tenant_id, placement_drive_id, academic_batch_id, candidate_profile_id,
            candidate_tenant_affiliation_id, candidate_access_grant_id,
            cgpa, active_backlogs, eligibility_status
        ) VALUES (
            '00000000-0000-4000-8000-000000000101',
            v_drive_id,
            v_batch_id,
            '00000000-0000-4000-8000-000000000301',
            v_affiliation_id,
            v_grant_id,
            8.00,
            3,
            'eligible'
        );
        RAISE EXCEPTION 'Expected excess active backlogs to fail';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;

    BEGIN
        INSERT INTO campus.placement_eligibility(
            tenant_id, placement_drive_id, academic_batch_id, candidate_profile_id,
            candidate_tenant_affiliation_id, candidate_access_grant_id
        ) VALUES (
            '00000000-0000-4000-8000-000000000101',
            v_drive_id,
            v_batch_id,
            '00000000-0000-4000-8000-000000000301',
            v_affiliation_id,
            NULL
        );
        RAISE EXCEPTION 'Expected eligibility without consent to fail';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;
END;
$$;

SET LOCAL ROLE talentra_app;
SELECT security.set_request_context(
    '00000000-0000-4000-8000-000000000003',
    '00000000-0000-4000-8000-000000000101'
);
DO $$
BEGIN
    IF (SELECT count(*) FROM campus.placement_eligibility) <> 1 THEN
        RAISE EXCEPTION 'Placement officer should see the consented eligible candidate';
    END IF;
END;
$$;

RESET ROLE;
UPDATE profile.candidate_access_grant
SET revoked_at = now()
WHERE id = (
    SELECT candidate_access_grant_id
    FROM campus.placement_eligibility
    WHERE id = '00000000-0000-4000-8000-000000000914'
);
SET LOCAL ROLE talentra_app;
SELECT security.set_request_context(
    '00000000-0000-4000-8000-000000000003',
    '00000000-0000-4000-8000-000000000101'
);
DO $$
BEGIN
    IF (SELECT count(*) FROM campus.placement_eligibility) <> 0 THEN
        RAISE EXCEPTION 'Revoked consent must hide placement eligibility';
    END IF;
END;
$$;

RESET ROLE;
UPDATE profile.candidate_access_grant
SET revoked_at = NULL
WHERE id = (
    SELECT candidate_access_grant_id
    FROM campus.placement_eligibility
    WHERE id = '00000000-0000-4000-8000-000000000914'
);
INSERT INTO profile.blocked_party(
    candidate_profile_id, blocked_user_account_id, block_reason_key, created_by
) VALUES (
    '00000000-0000-4000-8000-000000000301',
    '00000000-0000-4000-8000-000000000003',
    'block_reason.unwanted_contact',
    '00000000-0000-4000-8000-000000000007'
);
SET LOCAL ROLE talentra_app;
SELECT security.set_request_context(
    '00000000-0000-4000-8000-000000000003',
    '00000000-0000-4000-8000-000000000101'
);
DO $$
BEGIN
    IF (SELECT count(*) FROM campus.placement_eligibility) <> 0 THEN
        RAISE EXCEPTION 'Candidate block must hide placement eligibility';
    END IF;
END;
$$;

RESET ROLE;
SET LOCAL ROLE talentra_app;
SELECT security.set_request_context(
    '00000000-0000-4000-8000-000000000005',
    '00000000-0000-4000-8000-000000000102'
);
DO $$
BEGIN
    IF (SELECT count(*) FROM campus.placement_eligibility) <> 0 THEN
        RAISE EXCEPTION 'Employer tenant must not see university eligibility';
    END IF;
END;
$$;

ROLLBACK;
