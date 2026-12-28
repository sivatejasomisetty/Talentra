-- V030 only. Run in a freshly seeded, disposable QA database.
BEGIN;
DO $$
DECLARE
    candidate uuid := '00000000-0000-4000-8000-000000000301';
    actor uuid := '00000000-0000-4000-8000-000000000007';
BEGIN
    BEGIN
        UPDATE identity.user_account SET phone_e164='+14155550100',phone_country_code='IN' WHERE id=actor;
        RAISE EXCEPTION 'India country check missing';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    UPDATE identity.user_account SET phone_e164='+14155550100',phone_country_code='US' WHERE id=actor;
    UPDATE identity.user_account SET phone_verified_at=now() WHERE id=actor;
    UPDATE identity.user_account SET phone_e164='+919999000123',phone_country_code='IN' WHERE id=actor;
    IF NOT EXISTS (SELECT FROM identity.user_account WHERE id=actor AND phone_verified_at IS NULL)
    THEN RAISE EXCEPTION 'Old account verification persisted'; END IF;

    BEGIN
        INSERT INTO profile.candidate_contact(candidate_profile_id,contact_type_key,contact_value,phone_country_code)
        VALUES(candidate,'contact_type.phone','+14155550100','IN');
        RAISE EXCEPTION 'Country mismatch allowed';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO profile.candidate_contact(candidate_profile_id,contact_type_key,contact_value)
        VALUES(candidate,'contact_type.phone','1234');
        RAISE EXCEPTION 'Malformed contact allowed';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
END $$;

SET LOCAL ROLE talentra_app;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000007',NULL);
DO $$ BEGIN
    IF has_column_privilege(current_user,'profile.candidate_contact','is_verified','INSERT')
       OR has_column_privilege(current_user,'profile.candidate_contact','is_verified','UPDATE')
       OR has_table_privilege(current_user,'profile.candidate_activity_event','UPDATE')
    THEN RAISE EXCEPTION 'Runtime role can forge verification or overwrite activity'; END IF;
    BEGIN
        INSERT INTO profile.candidate_contact(candidate_profile_id,contact_type_key,contact_value,phone_country_code,is_primary)
        VALUES('00000000-0000-4000-8000-000000000301','contact_type.phone','+919999000456','IN',true);
        RAISE EXCEPTION 'Primary phone bypassed guarded path';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    IF profile.edit_private_phone('save',NULL,NULL,'IN','+14155550100') IS NOT NULL
        OR profile.edit_private_phone('save',NULL,NULL,'ZZ','+14155550100') IS NOT NULL
    THEN RAISE EXCEPTION 'Invalid phone admitted by workflow'; END IF;
    IF profile.edit_private_phone('save',NULL,NULL,'IN','+919999000456') IS DISTINCT FROM 'added'
    THEN RAISE EXCEPTION 'Creation failed'; END IF;
    IF profile.edit_private_phone('save',NULL,NULL,'IN','+919999000456') IS NOT NULL
    THEN RAISE EXCEPTION 'A stale create replaced a contact'; END IF;
END $$;
RESET ROLE;
-- Simulate a separate verifier. The runtime role has no such privilege.
UPDATE profile.candidate_contact SET is_verified=true
WHERE candidate_profile_id='00000000-0000-4000-8000-000000000301' AND contact_type_key='contact_type.phone' AND is_primary;

SET LOCAL ROLE talentra_app;
DO $$
DECLARE
    before_edit profile.candidate_contact%ROWTYPE;
    after_edit profile.candidate_contact%ROWTYPE;
    actor uuid := '00000000-0000-4000-8000-000000000007';
    candidate uuid := '00000000-0000-4000-8000-000000000301';
BEGIN
    SELECT * INTO STRICT before_edit FROM profile.candidate_contact
    WHERE candidate_profile_id=candidate AND is_primary AND contact_type_key='contact_type.phone';
    IF NOT before_edit.is_verified OR before_edit.visibility_key<>'visibility.private'
    THEN RAISE EXCEPTION 'Unexpected initial contact state'; END IF;
    PERFORM security.set_request_context('00000000-0000-4000-8000-000000000005','00000000-0000-4000-8000-000000000102');
    IF EXISTS(SELECT FROM profile.candidate_contact WHERE id=before_edit.id)
        OR profile.edit_private_phone('remove',before_edit.id,before_edit.row_version,NULL,NULL) IS NOT NULL
        OR profile.edit_private_phone('save',before_edit.id,before_edit.row_version,'US','+14155550100') IS NOT NULL
    THEN RAISE EXCEPTION 'Recruiter accessed private phone'; END IF;
    PERFORM security.set_request_context(actor,NULL);
    IF profile.edit_private_phone('save',before_edit.id,before_edit.row_version,'IN','+919999000456')
        IS DISTINCT FROM 'unchanged' THEN RAISE EXCEPTION 'Unchanged contact mutated'; END IF;
    IF profile.edit_private_phone('save',before_edit.id,before_edit.row_version,'US','+14155550100')
        IS DISTINCT FROM 'updated' THEN RAISE EXCEPTION 'Replacement failed'; END IF;
    SELECT * INTO STRICT after_edit FROM profile.candidate_contact WHERE id=before_edit.id;
    IF after_edit.is_verified OR after_edit.row_version<>before_edit.row_version+1 OR
       profile.edit_private_phone('remove',before_edit.id,before_edit.row_version,NULL,NULL) IS NOT NULL
    THEN RAISE EXCEPTION 'Stale contact write or verification'; END IF;
    IF profile.edit_private_phone('remove',after_edit.id,after_edit.row_version,NULL,NULL)
        IS DISTINCT FROM 'removed' THEN RAISE EXCEPTION 'Removal failed'; END IF;
    IF EXISTS(SELECT FROM profile.candidate_contact WHERE id=after_edit.id)
       OR NOT EXISTS(SELECT FROM profile.candidate_contact WHERE candidate_profile_id=candidate AND contact_type_key='contact_type.email')
    THEN RAISE EXCEPTION 'Removal affected wrong contact'; END IF;
    IF (SELECT count(*) FROM profile.candidate_activity_event WHERE candidate_profile_id=candidate
        AND activity_code LIKE 'contact.phone.%' AND metadata='{}'::jsonb)<>3
    THEN RAISE EXCEPTION 'Unexpected phone activity'; END IF;
END $$;
RESET ROLE;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM identity.user_account WHERE id='00000000-0000-4000-8000-000000000007' AND phone_e164='+919999000123')
    THEN RAISE EXCEPTION 'Private phone changed account login'; END IF;
END $$;
ROLLBACK;
