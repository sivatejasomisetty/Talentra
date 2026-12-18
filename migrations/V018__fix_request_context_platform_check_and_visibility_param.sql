-- Fix least-privilege context resolution and parameter naming in visibility grant function.
-- 1) Keep security.platform_role_grant inaccessible to talentra_app by checking it via SECURITY DEFINER helper.
CREATE OR REPLACE FUNCTION security.is_platform_admin(p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, security
AS $$
 SELECT EXISTS(
   SELECT 1
   FROM security.platform_role_grant pg
   JOIN security.role_definition rd ON rd.id = pg.role_definition_id
   WHERE pg.user_account_id = p_user_id
     AND pg.revoked_at IS NULL
     AND rd.role_code = 'platform_admin'
 )
$$;

CREATE OR REPLACE FUNCTION security.set_request_context(p_user_id uuid, p_tenant_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, security
AS $$
BEGIN
 IF p_user_id IS NULL THEN
  RAISE EXCEPTION 'Authenticated user context is required';
 END IF;
 IF p_tenant_id IS NOT NULL
    AND NOT security.is_tenant_member(p_tenant_id, p_user_id)
    AND NOT security.is_candidate_account(p_user_id)
    AND NOT security.is_gig_worker_account(p_user_id)
    AND NOT security.is_platform_admin(p_user_id)
 THEN
  RAISE EXCEPTION 'User is not authorised for requested tenant context';
 END IF;
 PERFORM set_config('app.user_id', p_user_id::text, true);
 PERFORM set_config('app.tenant_id', coalesce(p_tenant_id::text, ''), true);
END
$$;

-- 2) Fix parameter name mismatch (purpose_key -> p_purpose_key) in V015 recruitment.grant_application_visibility.
DROP FUNCTION IF EXISTS recruitment.grant_application_visibility(uuid, uuid, text, timestamptz);

CREATE FUNCTION recruitment.grant_application_visibility(
    p_application_id uuid,
    p_target_tenant_id uuid,
    p_purpose_key text,
    p_expires_at timestamptz DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, recruitment, profile, security
AS $$
DECLARE
 v_candidate_id uuid;
 v_grant_id uuid;
BEGIN
 SELECT a.candidate_profile_id INTO v_candidate_id
 FROM recruitment.application a
 JOIN profile.candidate_profile cp ON cp.id = a.candidate_profile_id
 WHERE a.id = p_application_id
   AND cp.user_account_id = security.current_user_id();
 IF v_candidate_id IS NULL THEN
  RAISE EXCEPTION 'Only the candidate who owns this application can grant visibility';
 END IF;
 IF NOT EXISTS(
   SELECT 1 FROM profile.candidate_tenant_affiliation af
   WHERE af.candidate_profile_id = v_candidate_id
     AND af.tenant_id = p_target_tenant_id
     AND af.affiliation_status_key = 'affiliation_status.active'
 ) THEN
  RAISE EXCEPTION 'Candidate does not have an active affiliation with target tenant';
 END IF;
 IF p_purpose_key NOT IN ('grant_purpose.placement_support', 'grant_purpose.profile_download') THEN
  RAISE EXCEPTION 'Unsupported visibility purpose';
 END IF;
 INSERT INTO recruitment.application_visibility_grant(application_id, tenant_id, purpose_key, expires_at, granted_by)
 VALUES (p_application_id, p_target_tenant_id, p_purpose_key, p_expires_at, security.current_user_id())
 ON CONFLICT (application_id, tenant_id, purpose_key) WHERE revoked_at IS NULL
 DO UPDATE SET expires_at = EXCLUDED.expires_at, granted_at = now(), granted_by = EXCLUDED.granted_by
 RETURNING id INTO v_grant_id;

 INSERT INTO profile.candidate_access_grant(candidate_profile_id, tenant_id, purpose_key, granted_by, expires_at)
 VALUES (v_candidate_id, p_target_tenant_id, p_purpose_key, security.current_user_id(), p_expires_at)
 ON CONFLICT (candidate_profile_id, tenant_id, purpose_key) WHERE revoked_at IS NULL
 DO UPDATE SET expires_at = EXCLUDED.expires_at, granted_at = now(), granted_by = EXCLUDED.granted_by;

 INSERT INTO security.audit_event(actor_user_id, tenant_id, action_code, resource_type, resource_id, metadata)
 VALUES (
   security.current_user_id(),
   p_target_tenant_id,
   'candidate.application.visibility.granted',
   'application',
   p_application_id,
   jsonb_build_object('purpose', p_purpose_key, 'expires_at', p_expires_at)
 );
 RETURN v_grant_id;
END
$$;

REVOKE ALL ON FUNCTION security.is_platform_admin(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION recruitment.grant_application_visibility(uuid, uuid, text, timestamptz) FROM PUBLIC;
DO $$
BEGIN
 IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'talentra_app') THEN
  EXECUTE 'GRANT EXECUTE ON FUNCTION security.is_platform_admin(uuid), recruitment.grant_application_visibility(uuid, uuid, text, timestamptz) TO talentra_app';
 END IF;
END
$$;
