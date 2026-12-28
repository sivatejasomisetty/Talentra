-- REQ-DIRECTORY. A workspace hint is never authorization. Apply the same
-- time and lifecycle checks when a user later submits a workspace ID.
CREATE OR REPLACE FUNCTION security.is_tenant_member(
    p_tenant_id uuid, p_user_id uuid DEFAULT security.current_user_id()
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $member$
 SELECT EXISTS (
    SELECT FROM tenant.tenant_membership m
    JOIN tenant.tenant t ON t.id=m.tenant_id
    JOIN identity.user_account u ON u.id=m.user_account_id
    WHERE m.tenant_id=p_tenant_id AND m.user_account_id=p_user_id
      AND m.membership_status_key='membership_status.active'
      AND m.joined_at<=now() AND m.ended_at IS NULL
      AND t.tenant_status_key='tenant_status.active' AND t.deleted_at IS NULL
      AND u.account_status_key='account_status.active' AND u.deleted_at IS NULL
 )
$member$;

CREATE OR REPLACE FUNCTION security.has_tenant_role(
    p_tenant_id uuid, p_role_code text, p_user_id uuid DEFAULT security.current_user_id()
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $role$
 SELECT security.is_tenant_member(p_tenant_id,p_user_id) AND EXISTS (
    SELECT FROM tenant.tenant_role_grant g
    JOIN security.role_definition r ON r.id=g.role_definition_id
    WHERE g.tenant_id=p_tenant_id AND g.user_account_id=p_user_id
      AND g.granted_at<=now() AND g.revoked_at IS NULL
      AND r.is_active AND r.role_code=p_role_code
 )
$role$;

-- The initial personal context has no selected tenant. Return just the
-- caller's own choices without changing tenant table policies.
CREATE FUNCTION security.my_workspaces(p_role text)
RETURNS TABLE(id uuid, tenant_name text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $directory$
 SELECT t.id, t.tenant_name::text
 FROM tenant.tenant_membership m
 JOIN tenant.tenant t ON t.id=m.tenant_id
 WHERE security.current_tenant_id() IS NULL
   AND m.user_account_id=security.current_user_id()
   AND p_role IN ('recruiter','employer_admin','tenant_admin','placement_officer',
                  'consultant','billing_admin')
   AND (p_role<>'placement_officer' OR t.tenant_type_key='tenant_type.university')
   AND security.has_tenant_role(m.tenant_id,p_role,m.user_account_id)
 ORDER BY t.tenant_name,t.id
$directory$;

REVOKE ALL ON FUNCTION security.my_workspaces(text) FROM PUBLIC;
DO $$ BEGIN
    IF EXISTS (SELECT FROM pg_roles WHERE rolname='talentra_app') THEN
        GRANT EXECUTE ON FUNCTION security.my_workspaces(text) TO talentra_app;
    END IF;
END $$;
