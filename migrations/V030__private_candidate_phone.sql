-- A login number and a candidate's preferred contact are independent.
-- Existing records with unknown country stay unknown. Do not guess from residence.
ALTER TABLE identity.user_account
  ADD CONSTRAINT ck_account_phone_country CHECK (
    phone_country_code IS NULL OR (
      phone_country_code::text ~ '^[A-Z]{2}$'
      AND (phone_country_code <> 'IN' OR phone_e164 IS NULL OR phone_e164 LIKE '+91%')
    )
  );

ALTER TABLE profile.candidate_contact
  ADD COLUMN phone_country_code char(2) REFERENCES master.country(country_code) ON DELETE RESTRICT,
  ADD COLUMN row_version bigint NOT NULL DEFAULT 1 CHECK (row_version > 0),
  ADD CONSTRAINT ck_contact_phone_format CHECK (
    CASE WHEN contact_type_key='contact_type.phone'
      THEN contact_value ~ '^\+[1-9][0-9]{7,14}$'
        AND (phone_country_code IS DISTINCT FROM 'IN' OR contact_value LIKE '+91%')
      ELSE phone_country_code IS NULL END
  );
CREATE UNIQUE INDEX uq_contact_primary_phone ON profile.candidate_contact(candidate_profile_id)
  WHERE contact_type_key='contact_type.phone' AND is_primary;

CREATE FUNCTION identity.reset_changed_phone_verification()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN
    IF (NEW.phone_e164,NEW.phone_country_code) IS DISTINCT FROM (OLD.phone_e164,OLD.phone_country_code)
    THEN NEW.phone_verified_at := NULL; END IF;
    RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION identity.reset_changed_phone_verification() FROM PUBLIC;
CREATE TRIGGER trg_account_phone_verification
    BEFORE UPDATE OF phone_e164,phone_country_code ON identity.user_account
    FOR EACH ROW EXECUTE FUNCTION identity.reset_changed_phone_verification();

CREATE FUNCTION profile.version_contact()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN
    NEW.row_version := OLD.row_version + 1;
    IF (NEW.contact_value,NEW.contact_type_key,NEW.phone_country_code,NEW.candidate_profile_id)
        IS DISTINCT FROM (OLD.contact_value,OLD.contact_type_key,OLD.phone_country_code,OLD.candidate_profile_id)
    THEN NEW.is_verified := false; END IF;
    RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION profile.version_contact() FROM PUBLIC;
CREATE TRIGGER trg_contact_version BEFORE UPDATE ON profile.candidate_contact
    FOR EACH ROW EXECUTE FUNCTION profile.version_contact();

-- Primary phone writes go through the owner-checked operation. Prevent both
-- conversion of a different contact into a primary phone and the reverse.
CREATE POLICY primary_phone_insert_guard ON profile.candidate_contact AS RESTRICTIVE FOR INSERT
    WITH CHECK (NOT (contact_type_key='contact_type.phone' AND is_primary));
CREATE POLICY primary_phone_update_guard ON profile.candidate_contact AS RESTRICTIVE FOR UPDATE
    USING (NOT (contact_type_key='contact_type.phone' AND is_primary))
    WITH CHECK (NOT (contact_type_key='contact_type.phone' AND is_primary));

-- The owner row serializes first creation. ID plus version distinguishes a
-- removed and recreated contact from an old browser tab with the same version.
CREATE FUNCTION profile.edit_private_phone(
    p_action text,p_id uuid,p_version bigint,p_country text,p_number text
) RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
    actor uuid := security.current_user_id();
    owner_id uuid;
    prior profile.candidate_contact%ROWTYPE;
    result text;
BEGIN
    IF actor IS NULL OR p_action IS NULL OR p_action NOT IN ('save','remove') THEN RETURN NULL; END IF;
    IF p_action='save' THEN
        IF p_country IS NULL OR p_country !~ '^[A-Z]{2}$'
           OR NOT EXISTS (SELECT FROM master.country WHERE country_code::text=p_country AND is_active)
           OR p_number IS NULL OR p_number !~ '^\+[1-9][0-9]{7,14}$'
           OR (p_country='IN' AND p_number NOT LIKE '+91%')
        THEN RETURN NULL; END IF;
    ELSIF p_number IS NOT NULL OR p_country IS NOT NULL OR p_id IS NULL THEN
        RETURN NULL;
    END IF;

    SELECT id INTO owner_id FROM profile.candidate_profile
    WHERE user_account_id=actor AND profile_status_key='profile_status.active' AND deleted_at IS NULL
    FOR UPDATE;
    IF NOT FOUND THEN RETURN NULL; END IF;
    SELECT * INTO prior FROM profile.candidate_contact
    WHERE candidate_profile_id=owner_id AND contact_type_key='contact_type.phone' AND is_primary
    FOR UPDATE;
    IF p_id IS DISTINCT FROM prior.id OR p_version IS DISTINCT FROM prior.row_version THEN
        RETURN NULL;
    END IF;
    IF p_action='remove' THEN
        DELETE FROM profile.candidate_contact WHERE id=prior.id;
        result := 'removed';
    ELSIF prior.id IS NULL THEN
        INSERT INTO profile.candidate_contact(candidate_profile_id,contact_type_key,phone_country_code,
            contact_value,is_primary,visibility_key,created_by)
        VALUES(owner_id,'contact_type.phone',p_country,p_number,true,'visibility.private',actor);
        result := 'added';
    ELSE
        IF prior.contact_value=p_number AND prior.phone_country_code=p_country
           AND prior.visibility_key='visibility.private' THEN RETURN 'unchanged'; END IF;
        UPDATE profile.candidate_contact SET contact_value=p_number,
            phone_country_code=p_country,visibility_key='visibility.private'
        WHERE id=prior.id;
        result := 'updated';
    END IF;

    -- Personal activity has no employer context. Keep all phone digits out of it.
    INSERT INTO profile.candidate_activity_event(candidate_profile_id,user_account_id,activity_code)
    VALUES(owner_id,actor,'contact.phone.'||result);
    RETURN result;
END $$;
REVOKE ALL ON FUNCTION profile.edit_private_phone(text,uuid,bigint,text,text) FROM PUBLIC;

DO $$ BEGIN
    IF EXISTS (SELECT FROM pg_roles WHERE rolname='talentra_app') THEN
        REVOKE INSERT,UPDATE,DELETE ON profile.candidate_contact FROM talentra_app;
        GRANT INSERT(candidate_profile_id,contact_type_key,contact_value,is_primary,visibility_key,phone_country_code),
              UPDATE(contact_type_key,contact_value,is_primary,visibility_key,phone_country_code)
              ON profile.candidate_contact TO talentra_app;
        REVOKE INSERT,UPDATE,DELETE ON profile.candidate_activity_event FROM talentra_app;
        GRANT EXECUTE ON FUNCTION profile.edit_private_phone(text,uuid,bigint,text,text) TO talentra_app;
    END IF;
END $$;
