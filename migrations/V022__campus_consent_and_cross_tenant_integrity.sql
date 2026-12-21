-- Campus placement drives belong to the university tenant, while linked jobs
-- belong to the employer tenant. Preserve both ownership contexts explicitly.
ALTER TABLE campus.placement_drive
    ADD COLUMN job_owner_tenant_id uuid;

UPDATE campus.placement_drive d
SET job_owner_tenant_id = j.tenant_id
FROM recruitment.job_requirement j
WHERE j.id = d.job_requirement_id;

ALTER TABLE campus.placement_drive
    ADD CONSTRAINT ck_placement_drive_job_owner_pair
        CHECK ((job_requirement_id IS NULL) = (job_owner_tenant_id IS NULL)),
    DROP CONSTRAINT placement_drive_job_requirement_id_fkey,
    ADD CONSTRAINT fk_placement_drive_job_owner
        FOREIGN KEY (job_requirement_id, job_owner_tenant_id)
        REFERENCES recruitment.job_requirement(id, tenant_id) ON DELETE RESTRICT;

CREATE INDEX idx_placement_drive_job_owner
    ON campus.placement_drive(job_requirement_id, job_owner_tenant_id)
    WHERE job_requirement_id IS NOT NULL;

-- Eligibility now records the specific university affiliation and live
-- placement-purpose consent that authorized the record.
ALTER TABLE profile.candidate_tenant_affiliation
    ADD CONSTRAINT uq_candidate_affiliation_authorization_ref
        UNIQUE (id, candidate_profile_id, tenant_id);

ALTER TABLE profile.candidate_access_grant
    ADD CONSTRAINT uq_candidate_grant_authorization_ref
        UNIQUE (id, candidate_profile_id, tenant_id);

ALTER TABLE campus.placement_eligibility
    ADD COLUMN candidate_tenant_affiliation_id uuid,
    ADD COLUMN candidate_access_grant_id uuid;

WITH active_affiliation AS (
    SELECT DISTINCT ON (tenant_id, candidate_profile_id)
           id, tenant_id, candidate_profile_id
    FROM profile.candidate_tenant_affiliation
    WHERE affiliation_status_key = 'affiliation_status.active'
      AND (end_date IS NULL OR end_date >= current_date)
    ORDER BY tenant_id, candidate_profile_id,
             start_date DESC NULLS LAST, created_at DESC, id
)
UPDATE campus.placement_eligibility e
SET candidate_tenant_affiliation_id = a.id
FROM active_affiliation a
WHERE a.tenant_id = e.tenant_id
  AND a.candidate_profile_id = e.candidate_profile_id;

WITH active_grant AS (
    SELECT DISTINCT ON (tenant_id, candidate_profile_id)
           id, tenant_id, candidate_profile_id
    FROM profile.candidate_access_grant
    WHERE purpose_key = 'grant_purpose.placement_support'
      AND revoked_at IS NULL
      AND (expires_at IS NULL OR expires_at > now())
    ORDER BY tenant_id, candidate_profile_id, granted_at DESC, id
)
UPDATE campus.placement_eligibility e
SET candidate_access_grant_id = g.id
FROM active_grant g
WHERE g.tenant_id = e.tenant_id
  AND g.candidate_profile_id = e.candidate_profile_id;

ALTER TABLE campus.placement_eligibility
    ADD CONSTRAINT fk_placement_eligibility_affiliation
        FOREIGN KEY (candidate_tenant_affiliation_id, candidate_profile_id, tenant_id)
        REFERENCES profile.candidate_tenant_affiliation(id, candidate_profile_id, tenant_id)
        ON DELETE RESTRICT,
    ADD CONSTRAINT fk_placement_eligibility_candidate_grant
        FOREIGN KEY (candidate_access_grant_id, candidate_profile_id, tenant_id)
        REFERENCES profile.candidate_access_grant(id, candidate_profile_id, tenant_id)
        ON DELETE RESTRICT,
    ADD CONSTRAINT ck_placement_eligibility_authorization_required
        CHECK (candidate_tenant_affiliation_id IS NOT NULL
           AND candidate_access_grant_id IS NOT NULL) NOT VALID;

CREATE INDEX idx_placement_eligibility_authorization
    ON campus.placement_eligibility(
        tenant_id, candidate_profile_id,
        candidate_tenant_affiliation_id, candidate_access_grant_id
    );

CREATE OR REPLACE FUNCTION campus.validate_placement_eligibility_authorization()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, campus, profile, security
AS $$
BEGIN
    IF NEW.candidate_tenant_affiliation_id IS NULL
       OR NOT EXISTS (
           SELECT 1
           FROM profile.candidate_tenant_affiliation a
           WHERE a.id = NEW.candidate_tenant_affiliation_id
             AND a.candidate_profile_id = NEW.candidate_profile_id
             AND a.tenant_id = NEW.tenant_id
             AND a.affiliation_status_key = 'affiliation_status.active'
             AND (a.end_date IS NULL OR a.end_date >= current_date)
       ) THEN
        RAISE EXCEPTION 'Placement eligibility requires an active candidate affiliation for this tenant'
            USING ERRCODE = 'check_violation';
    END IF;

    IF NEW.candidate_access_grant_id IS NULL
       OR NOT EXISTS (
           SELECT 1
           FROM profile.candidate_access_grant g
           WHERE g.id = NEW.candidate_access_grant_id
             AND g.candidate_profile_id = NEW.candidate_profile_id
             AND g.tenant_id = NEW.tenant_id
             AND g.purpose_key = 'grant_purpose.placement_support'
             AND g.revoked_at IS NULL
             AND (g.expires_at IS NULL OR g.expires_at > now())
       ) THEN
        RAISE EXCEPTION 'Placement eligibility requires live placement-purpose candidate consent'
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_placement_eligibility_authorization
    BEFORE INSERT OR UPDATE OF tenant_id, candidate_profile_id,
        candidate_tenant_affiliation_id, candidate_access_grant_id
    ON campus.placement_eligibility
    FOR EACH ROW
    EXECUTE FUNCTION campus.validate_placement_eligibility_authorization();

DO $$
DECLARE
    tbl text;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'academic_department',
        'academic_program',
        'academic_batch',
        'placement_drive'
    ]
    LOOP
        EXECUTE format('DROP POLICY IF EXISTS tenant_isolation_%I ON campus.%I', tbl, tbl);
        EXECUTE format(
            'CREATE POLICY campus_staff_%I ON campus.%I
             FOR ALL
             USING (
                 tenant_id = security.current_tenant_id()
                 AND (
                     security.has_tenant_role(tenant_id, ''tenant_admin'')
                     OR security.has_tenant_role(tenant_id, ''placement_officer'')
                 )
             )
             WITH CHECK (
                 tenant_id = security.current_tenant_id()
                 AND (
                     security.has_tenant_role(tenant_id, ''tenant_admin'')
                     OR security.has_tenant_role(tenant_id, ''placement_officer'')
                 )
             )',
            tbl, tbl
        );
    END LOOP;
END;
$$;

DROP POLICY IF EXISTS tenant_isolation_placement_eligibility
    ON campus.placement_eligibility;

CREATE POLICY campus_placement_eligibility_authorized
ON campus.placement_eligibility
FOR ALL
USING (
    tenant_id = security.current_tenant_id()
    AND (
        security.has_tenant_role(tenant_id, 'tenant_admin')
        OR security.has_tenant_role(tenant_id, 'placement_officer')
    )
    AND EXISTS (
        SELECT 1
        FROM profile.candidate_tenant_affiliation a
        WHERE a.id = candidate_tenant_affiliation_id
          AND a.candidate_profile_id = campus.placement_eligibility.candidate_profile_id
          AND a.tenant_id = campus.placement_eligibility.tenant_id
          AND a.affiliation_status_key = 'affiliation_status.active'
          AND (a.end_date IS NULL OR a.end_date >= current_date)
    )
    AND EXISTS (
        SELECT 1
        FROM profile.candidate_access_grant g
        WHERE g.id = candidate_access_grant_id
          AND g.candidate_profile_id = campus.placement_eligibility.candidate_profile_id
          AND g.tenant_id = campus.placement_eligibility.tenant_id
          AND g.purpose_key = 'grant_purpose.placement_support'
          AND g.revoked_at IS NULL
          AND (g.expires_at IS NULL OR g.expires_at > now())
    )
    AND security.has_candidate_grant(
        candidate_profile_id, tenant_id, 'grant_purpose.placement_support'
    )
    AND NOT security.is_blocked_from_candidate(candidate_profile_id)
)
WITH CHECK (
    tenant_id = security.current_tenant_id()
    AND (
        security.has_tenant_role(tenant_id, 'tenant_admin')
        OR security.has_tenant_role(tenant_id, 'placement_officer')
    )
    AND EXISTS (
        SELECT 1
        FROM profile.candidate_tenant_affiliation a
        WHERE a.id = candidate_tenant_affiliation_id
          AND a.candidate_profile_id = campus.placement_eligibility.candidate_profile_id
          AND a.tenant_id = campus.placement_eligibility.tenant_id
          AND a.affiliation_status_key = 'affiliation_status.active'
          AND (a.end_date IS NULL OR a.end_date >= current_date)
    )
    AND EXISTS (
        SELECT 1
        FROM profile.candidate_access_grant g
        WHERE g.id = candidate_access_grant_id
          AND g.candidate_profile_id = campus.placement_eligibility.candidate_profile_id
          AND g.tenant_id = campus.placement_eligibility.tenant_id
          AND g.purpose_key = 'grant_purpose.placement_support'
          AND g.revoked_at IS NULL
          AND (g.expires_at IS NULL OR g.expires_at > now())
    )
    AND security.has_candidate_grant(
        candidate_profile_id, tenant_id, 'grant_purpose.placement_support'
    )
    AND NOT security.is_blocked_from_candidate(candidate_profile_id)
);
