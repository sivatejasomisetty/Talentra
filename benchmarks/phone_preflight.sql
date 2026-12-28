-- V029 before V030. Owner-only count checks. No IDs or phone values leave the server.
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY;
DO $$ BEGIN
    IF row_security_active('identity.user_account'::regclass)
        OR row_security_active('profile.candidate_contact'::regclass) THEN
        RAISE EXCEPTION 'Incomplete visibility. Run on the approved target as the migration owner.';
    END IF;
END $$;
SELECT
    (SELECT count(*) FROM identity.user_account WHERE phone_country_code IS NOT NULL
       AND (phone_country_code::text !~ '^[A-Z]{2}$'
            OR (phone_country_code='IN' AND phone_e164 IS NOT NULL AND phone_e164 NOT LIKE '+91%')))
        AS account_country_errors,
    (SELECT count(*) FROM profile.candidate_contact WHERE contact_type_key='contact_type.phone'
       AND contact_value !~ '^\+[1-9][0-9]{7,14}$') AS invalid_phone_contacts,
    (SELECT count(*) FROM (
        SELECT candidate_profile_id FROM profile.candidate_contact
        WHERE contact_type_key='contact_type.phone' AND is_primary
        GROUP BY candidate_profile_id HAVING count(*)>1
    ) AS duplicates) AS profiles_with_multiple_primary_phones;
ROLLBACK;
