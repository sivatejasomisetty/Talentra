-- Keep employer and audited platform reads under V012. Cross-tenant placement
-- reads additionally require both live permissions and a current student link.
CREATE POLICY application_placement_guard ON recruitment.application
AS RESTRICTIVE FOR SELECT USING (
    tenant_id = security.current_tenant_id() OR security.platform_access_active()
    OR (
        NOT security.is_blocked_from_candidate(candidate_profile_id)
        AND EXISTS (
            SELECT 1 FROM recruitment.application_visibility_grant v
            JOIN tenant.tenant t ON t.id=v.tenant_id
            JOIN profile.candidate_tenant_affiliation f ON f.tenant_id=t.id
            JOIN profile.candidate_access_grant g
              ON g.tenant_id=t.id AND g.candidate_profile_id=f.candidate_profile_id
            WHERE v.application_id=application.id AND t.id=security.current_tenant_id()
              AND t.tenant_type_key='tenant_type.university'
              AND t.tenant_status_key='tenant_status.active' AND t.deleted_at IS NULL
              AND f.candidate_profile_id=application.candidate_profile_id
              AND f.affiliation_type_key='affiliation_type.student'
              AND f.affiliation_status_key='affiliation_status.active'
              AND (f.start_date IS NULL OR f.start_date<=current_date)
              AND (f.end_date IS NULL OR f.end_date>=current_date)
              AND v.purpose_key='grant_purpose.placement_support' AND g.purpose_key=v.purpose_key
              AND v.revoked_at IS NULL AND v.granted_at<=now()
              AND (v.expires_at IS NULL OR v.expires_at>now())
              AND g.revoked_at IS NULL AND g.granted_at<=now()
              AND (g.expires_at IS NULL OR g.expires_at>now())
        )
    )
);

-- Students are external to university staff membership. Return only their
-- own links, including ended affiliations so consent can still be withdrawn.
CREATE FUNCTION campus.student_permissions()
RETURNS TABLE(university_id uuid, university_name text, affiliated boolean,
              grant_id uuid, granted_at timestamptz, expires_at timestamptz,
              consent_active boolean, shared_applications bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
    WITH links AS (
        SELECT t.id, t.tenant_name::text AS name, p.id AS student,
               (t.deleted_at IS NULL AND t.tenant_status_key='tenant_status.active'
                AND f.affiliation_status_key='affiliation_status.active'
                AND (f.start_date IS NULL OR f.start_date<=current_date)
                AND (f.end_date IS NULL OR f.end_date>=current_date)) AS affiliated,
               g.id AS consent, g.granted_at, g.expires_at,
               (g.id IS NOT NULL AND g.granted_at<=now()
                AND (g.expires_at IS NULL OR g.expires_at>now())) AS active
        FROM profile.candidate_profile p
        JOIN profile.candidate_tenant_affiliation f ON f.candidate_profile_id=p.id
        JOIN tenant.tenant t ON t.id=f.tenant_id
        LEFT JOIN profile.candidate_access_grant g
          ON g.candidate_profile_id=p.id AND g.tenant_id=t.id
         AND g.purpose_key='grant_purpose.placement_support' AND g.revoked_at IS NULL
        WHERE p.user_account_id=security.current_user_id() AND p.deleted_at IS NULL
          AND f.affiliation_type_key='affiliation_type.student'
          AND t.tenant_type_key='tenant_type.university'
    )
    SELECT l.id,l.name,l.affiliated,l.consent,l.granted_at,l.expires_at,l.active,
           CASE WHEN l.affiliated AND l.active THEN (
               SELECT count(*) FROM recruitment.application a
               JOIN recruitment.application_visibility_grant v ON v.application_id=a.id
               WHERE a.candidate_profile_id=l.student AND a.tenant_id<>l.id AND v.tenant_id=l.id
                 AND v.purpose_key='grant_purpose.placement_support'
                 AND v.granted_at<=now() AND v.revoked_at IS NULL
                 AND (v.expires_at IS NULL OR v.expires_at>now())
           ) ELSE 0 END
    FROM links l
$$;

-- Private helper. Only call after locking the actor's profile.
CREATE FUNCTION campus.end_application_sharing(p_candidate uuid, p_university uuid)
RETURNS bigint LANGUAGE sql VOLATILE SET search_path=pg_catalog AS $$
    WITH ended AS (
        UPDATE recruitment.application_visibility_grant v
        SET revoked_at=clock_timestamp()
        FROM recruitment.application a
        WHERE v.application_id=a.id AND a.candidate_profile_id=p_candidate
          AND v.tenant_id=p_university AND v.purpose_key='grant_purpose.placement_support'
          AND v.revoked_at IS NULL
        RETURNING v.id
    )
    SELECT count(*) FROM ended
$$;

CREATE FUNCTION campus.revoke_placement_access(p_grant uuid,p_expected timestamptz)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
    student uuid;
    university uuid := security.current_tenant_id();
    ended bigint;
BEGIN
    SELECT id INTO student FROM profile.candidate_profile
    WHERE user_account_id=security.current_user_id() AND deleted_at IS NULL FOR UPDATE;
    IF NOT FOUND THEN RETURN NULL; END IF;
    UPDATE profile.candidate_access_grant
       SET revoked_at=clock_timestamp()
     WHERE id=p_grant AND candidate_profile_id=student AND tenant_id=university
       AND granted_at=p_expected AND purpose_key='grant_purpose.placement_support'
       AND revoked_at IS NULL;
    IF NOT FOUND THEN RETURN NULL; END IF;
    ended := campus.end_application_sharing(student,university);
    INSERT INTO security.audit_event(actor_user_id,tenant_id,action_code,resource_type,resource_id,metadata)
    VALUES (security.current_user_id(),university,'candidate.placement.revoked',
            'candidate_access_grant',p_grant,jsonb_build_object('application_grants',ended));
    RETURN ended;
END
$$;

CREATE FUNCTION campus.share_application(p_application uuid,p_days integer,p_grant uuid,p_expected timestamptz)
RETURNS timestamptz LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
    student uuid;
    university uuid := security.current_tenant_id();
    prior profile.candidate_access_grant%ROWTYPE;
    until_at timestamptz;
BEGIN
    IF p_days IS NULL OR p_days NOT IN (7,30,90) THEN RETURN NULL; END IF;
    SELECT id INTO student FROM profile.candidate_profile
    WHERE user_account_id=security.current_user_id() AND deleted_at IS NULL FOR UPDATE;
    IF NOT FOUND THEN RETURN NULL; END IF;
    PERFORM 1 FROM recruitment.application a
    JOIN profile.candidate_tenant_affiliation f ON f.candidate_profile_id=a.candidate_profile_id
    JOIN tenant.tenant t ON t.id=f.tenant_id
    WHERE a.id=p_application AND a.candidate_profile_id=student AND a.tenant_id<>university
      AND a.application_status_key<>'application_status.withdrawn'
      AND t.id=university AND t.tenant_type_key='tenant_type.university'
      AND t.tenant_status_key='tenant_status.active' AND t.deleted_at IS NULL
      AND f.affiliation_type_key='affiliation_type.student'
      AND f.affiliation_status_key='affiliation_status.active'
      AND (f.start_date IS NULL OR f.start_date<=current_date)
      AND (f.end_date IS NULL OR f.end_date>=current_date)
    FOR SHARE OF a,f,t;
    IF NOT FOUND THEN RETURN NULL; END IF;

    SELECT * INTO prior FROM profile.candidate_access_grant
    WHERE candidate_profile_id=student AND tenant_id=university
      AND purpose_key='grant_purpose.placement_support' AND revoked_at IS NULL FOR UPDATE;
    IF prior.id IS DISTINCT FROM p_grant OR prior.granted_at IS DISTINCT FROM p_expected
       OR prior.granted_at>now() THEN RETURN NULL; END IF;
    -- A new consent must never silently reactivate older application grants
    -- or eligibility rows linked to an expired consent.
    IF prior.id IS NULL OR prior.expires_at<=now() THEN
        UPDATE profile.candidate_access_grant SET revoked_at=clock_timestamp() WHERE id=prior.id;
        PERFORM campus.end_application_sharing(student,university);
    END IF;
    until_at := now() + p_days * interval '24 hours';
    PERFORM recruitment.grant_application_visibility(p_application,university,
            'grant_purpose.placement_support',until_at);
    -- V018 sets both expiries. Preserve longer existing profile permission for
    -- other applications, while limiting this application to the selected term.
    UPDATE profile.candidate_access_grant
       SET granted_at=now(),
           expires_at=CASE WHEN prior.id IS NOT NULL AND
                        (prior.expires_at IS NULL OR prior.expires_at>until_at)
                        THEN prior.expires_at ELSE until_at END
     WHERE candidate_profile_id=student AND tenant_id=university
       AND purpose_key='grant_purpose.placement_support' AND revoked_at IS NULL;
    RETURN until_at;
END
$$;

REVOKE ALL ON FUNCTION campus.student_permissions(),campus.end_application_sharing(uuid,uuid),
    campus.share_application(uuid,integer,uuid,timestamptz),
    campus.revoke_placement_access(uuid,timestamptz) FROM PUBLIC;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='talentra_app') THEN
        REVOKE EXECUTE ON FUNCTION recruitment.grant_application_visibility(uuid,uuid,text,timestamptz) FROM talentra_app;
        GRANT EXECUTE ON FUNCTION campus.student_permissions(),
            campus.share_application(uuid,integer,uuid,timestamptz),
            campus.revoke_placement_access(uuid,timestamptz) TO talentra_app;
    END IF;
END $$;
