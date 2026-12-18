-- This migration establishes a trusted backend context contract. GUC values are NOT authentication.
-- The API must authenticate the token, resolve user+tenant membership server-side, then set context per transaction.
CREATE OR REPLACE FUNCTION security.current_user_id() RETURNS uuid
LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('app.user_id',true),'')::uuid $$;
CREATE OR REPLACE FUNCTION security.current_tenant_id() RETURNS uuid
LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('app.tenant_id',true),'')::uuid $$;

-- Narrow SECURITY DEFINER functions avoid recursive RLS when policies check membership/roles.
-- Ensure the migration/table owner is a non-login owner role; app runtime role must not own tables or be BYPASSRLS.
CREATE OR REPLACE FUNCTION security.is_tenant_member(p_tenant_id uuid,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,tenant,master AS $$
 SELECT EXISTS (SELECT 1 FROM tenant.tenant_membership m
  WHERE m.tenant_id=p_tenant_id AND m.user_account_id=p_user_id
    AND m.membership_status_key='membership_status.active' AND m.ended_at IS NULL)
$$;
CREATE OR REPLACE FUNCTION security.has_tenant_role(p_tenant_id uuid,p_role_code text,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,tenant,security AS $$
 SELECT EXISTS (
  SELECT 1 FROM tenant.tenant_role_grant g JOIN security.role_definition r ON r.id=g.role_definition_id
  WHERE g.tenant_id=p_tenant_id AND g.user_account_id=p_user_id AND g.revoked_at IS NULL AND r.role_code=p_role_code
 )
$$;
CREATE OR REPLACE FUNCTION security.is_assigned_job_member(p_job_id uuid,p_tenant_id uuid,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,recruitment AS $$
 SELECT EXISTS(SELECT 1 FROM recruitment.job_team_member m WHERE m.job_requirement_id=p_job_id
  AND m.tenant_id=p_tenant_id AND m.user_account_id=p_user_id AND m.revoked_at IS NULL)
$$;
CREATE OR REPLACE FUNCTION security.has_candidate_grant(p_candidate_id uuid,p_tenant_id uuid,p_purpose text DEFAULT NULL)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,profile AS $$
 SELECT EXISTS(SELECT 1 FROM profile.candidate_access_grant g WHERE g.candidate_profile_id=p_candidate_id
  AND g.tenant_id=p_tenant_id AND g.revoked_at IS NULL AND (g.expires_at IS NULL OR g.expires_at>now())
  AND (p_purpose IS NULL OR g.purpose_key=p_purpose))
$$;
CREATE OR REPLACE FUNCTION security.is_blocked_from_candidate(p_candidate_id uuid,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,profile,organisation AS $$
 SELECT EXISTS(
   SELECT 1 FROM profile.blocked_party b
   LEFT JOIN organisation.organisation_membership om ON om.organisation_id=b.blocked_organisation_id
   WHERE b.candidate_profile_id=p_candidate_id AND b.revoked_at IS NULL
     AND (b.blocked_user_account_id=p_user_id OR (om.user_account_id=p_user_id AND om.membership_status_key='membership_status.active'))
 )
$$;

CREATE OR REPLACE FUNCTION security.set_request_context(p_user_id uuid,p_tenant_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,security AS $$
BEGIN
 IF p_user_id IS NULL THEN RAISE EXCEPTION 'Authenticated user context is required'; END IF;
 IF p_tenant_id IS NOT NULL AND NOT security.is_tenant_member(p_tenant_id,p_user_id)
    AND NOT EXISTS(SELECT 1 FROM security.platform_role_grant pg JOIN security.role_definition rd ON rd.id=pg.role_definition_id
                   WHERE pg.user_account_id=p_user_id AND pg.revoked_at IS NULL AND rd.role_code='platform_admin')
 THEN RAISE EXCEPTION 'User is not a member of the requested tenant'; END IF;
 PERFORM set_config('app.user_id',p_user_id::text,true);
 PERFORM set_config('app.tenant_id',coalesce(p_tenant_id::text,''),true);
END $$;

-- Core workspace RLS. Global identity/profile records have deliberately narrower policies.
ALTER TABLE tenant.tenant ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_read_member ON tenant.tenant FOR SELECT
 USING(id=security.current_tenant_id() AND security.is_tenant_member(id));
CREATE POLICY tenant_admin_update ON tenant.tenant FOR UPDATE
 USING(id=security.current_tenant_id() AND security.has_tenant_role(id,'tenant_admin'))
 WITH CHECK(id=security.current_tenant_id() AND security.has_tenant_role(id,'tenant_admin'));

ALTER TABLE tenant.tenant_membership ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_membership_read ON tenant.tenant_membership FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (user_account_id=security.current_user_id() OR security.has_tenant_role(tenant_id,'tenant_admin')));
CREATE POLICY tenant_membership_admin_write ON tenant.tenant_membership FOR ALL
 USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'))
 WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));

ALTER TABLE tenant.tenant_role_grant ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_role_grant_read ON tenant.tenant_role_grant FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (user_account_id=security.current_user_id() OR security.has_tenant_role(tenant_id,'tenant_admin')));
CREATE POLICY tenant_role_grant_admin_write ON tenant.tenant_role_grant FOR ALL
 USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'))
 WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));

ALTER TABLE organisation.organisation ENABLE ROW LEVEL SECURITY;
CREATE POLICY organisation_tenant_access ON organisation.organisation FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
CREATE POLICY organisation_admin_write ON organisation.organisation FOR ALL
 USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'))
 WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));

ALTER TABLE organisation.organisation_membership ENABLE ROW LEVEL SECURITY;
CREATE POLICY organisation_membership_read ON organisation.organisation_membership FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (user_account_id=security.current_user_id() OR security.has_tenant_role(tenant_id,'tenant_admin')));
CREATE POLICY organisation_membership_admin_write ON organisation.organisation_membership FOR ALL
 USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'))
 WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));

ALTER TABLE recruitment.job_requirement ENABLE ROW LEVEL SECURITY;
CREATE POLICY job_read_scope ON recruitment.job_requirement FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (
   security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')
   OR security.is_assigned_job_member(id,tenant_id)
 ));
CREATE POLICY job_write_scope ON recruitment.job_requirement FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));

ALTER TABLE recruitment.job_team_member ENABLE ROW LEVEL SECURITY;
CREATE POLICY job_team_read_scope ON recruitment.job_team_member FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (user_account_id=security.current_user_id() OR security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
CREATE POLICY job_team_admin_write ON recruitment.job_team_member FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));

ALTER TABLE recruitment.application ENABLE ROW LEVEL SECURITY;
CREATE POLICY application_read_scope ON recruitment.application FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (
   candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
   OR security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')
   OR security.is_assigned_job_member(job_requirement_id,tenant_id)
   OR EXISTS(SELECT 1 FROM recruitment.application_visibility_grant vg WHERE vg.application_id=id AND vg.tenant_id=security.current_tenant_id()
      AND vg.revoked_at IS NULL AND (vg.expires_at IS NULL OR vg.expires_at>now()))
 ));
CREATE POLICY application_candidate_insert ON recruitment.application FOR INSERT
 WITH CHECK(candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
   AND tenant_id=security.current_tenant_id());
CREATE POLICY application_employer_update ON recruitment.application FOR UPDATE
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin') OR security.is_assigned_job_member(job_requirement_id,tenant_id)))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin') OR security.is_assigned_job_member(job_requirement_id,tenant_id)));

ALTER TABLE profile.candidate_profile ENABLE ROW LEVEL SECURITY;
CREATE POLICY candidate_self_read ON profile.candidate_profile FOR SELECT
 USING(user_account_id=security.current_user_id());
CREATE POLICY candidate_tenant_grant_read ON profile.candidate_profile FOR SELECT
 USING(security.has_candidate_grant(id,security.current_tenant_id()) AND NOT security.is_blocked_from_candidate(id));
CREATE POLICY candidate_self_update ON profile.candidate_profile FOR UPDATE
 USING(user_account_id=security.current_user_id()) WITH CHECK(user_account_id=security.current_user_id());

ALTER TABLE profile.candidate_contact ENABLE ROW LEVEL SECURITY;
CREATE POLICY candidate_contact_self_or_grant ON profile.candidate_contact FOR SELECT
 USING(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id())
 OR (visibility_key='visibility.granted' AND security.has_candidate_grant(candidate_profile_id,security.current_tenant_id()) AND NOT security.is_blocked_from_candidate(candidate_profile_id)));
CREATE POLICY candidate_contact_self_write ON profile.candidate_contact FOR ALL
 USING(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id()))
 WITH CHECK(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id()));

-- RLS on gig, wallet, licence, sourcing is tenant-scoped in this MVP; specific consultant acceptance and
-- candidate-block checks must also be enforced by API/service functions before exposing candidate PII.
ALTER TABLE gig.gig_request ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_request_tenant_read ON gig.gig_request FOR SELECT USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
CREATE POLICY gig_request_tenant_write ON gig.gig_request FOR ALL USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin')) WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));
ALTER TABLE gig.gig_application ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_application_tenant_scope ON gig.gig_application FOR ALL USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id)) WITH CHECK(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
ALTER TABLE billing.wallet ENABLE ROW LEVEL SECURITY;
CREATE POLICY wallet_tenant_admin ON billing.wallet FOR ALL USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin')) WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));
ALTER TABLE licensing.licence ENABLE ROW LEVEL SECURITY;
CREATE POLICY licence_tenant_admin ON licensing.licence FOR ALL USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin')) WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));

-- RLS is not granted by enabling it: grant least-privilege table/function permissions separately.
-- The runtime role must not own tables, must not be superuser/BYPASSRLS, and must not be exposed to browsers.
