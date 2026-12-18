-- Candidate-approved application visibility for affiliated universities/placement cells.
CREATE UNIQUE INDEX uq_application_visibility_grant_active ON recruitment.application_visibility_grant(application_id,tenant_id,purpose_key) WHERE revoked_at IS NULL;
CREATE OR REPLACE FUNCTION recruitment.grant_application_visibility(p_application_id uuid,p_target_tenant_id uuid,purpose_key text,p_expires_at timestamptz DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,recruitment,profile,security AS $$
DECLARE v_candidate_id uuid; v_grant_id uuid;
BEGIN
 SELECT a.candidate_profile_id INTO v_candidate_id FROM recruitment.application a
 JOIN profile.candidate_profile cp ON cp.id=a.candidate_profile_id
 WHERE a.id=p_application_id AND cp.user_account_id=security.current_user_id();
 IF v_candidate_id IS NULL THEN RAISE EXCEPTION 'Only the candidate who owns this application can grant visibility'; END IF;
 IF NOT EXISTS(SELECT 1 FROM profile.candidate_tenant_affiliation af WHERE af.candidate_profile_id=v_candidate_id
   AND af.tenant_id=p_target_tenant_id AND af.affiliation_status_key='affiliation_status.active')
 THEN RAISE EXCEPTION 'Candidate does not have an active affiliation with target tenant'; END IF;
 IF p_purpose_key NOT IN ('grant_purpose.placement_support','grant_purpose.profile_download') THEN RAISE EXCEPTION 'Unsupported visibility purpose'; END IF;
 INSERT INTO recruitment.application_visibility_grant(application_id,tenant_id,purpose_key,expires_at,granted_by)
 VALUES(p_application_id,p_target_tenant_id,p_purpose_key,p_expires_at,security.current_user_id())
 ON CONFLICT(application_id,tenant_id,purpose_key) WHERE revoked_at IS NULL DO UPDATE SET expires_at=EXCLUDED.expires_at,granted_at=now(),granted_by=EXCLUDED.granted_by
 RETURNING id INTO v_grant_id;
 INSERT INTO profile.candidate_access_grant(candidate_profile_id,tenant_id,purpose_key,granted_by,expires_at)
 VALUES(v_candidate_id,p_target_tenant_id,p_purpose_key,security.current_user_id(),p_expires_at)
 ON CONFLICT(candidate_profile_id,tenant_id,purpose_key) WHERE revoked_at IS NULL DO UPDATE SET expires_at=EXCLUDED.expires_at,granted_at=now(),granted_by=EXCLUDED.granted_by;
 INSERT INTO security.audit_event(actor_user_id,tenant_id,action_code,resource_type,resource_id,metadata)
 VALUES(security.current_user_id(),p_target_tenant_id,'candidate.application.visibility.granted','application',p_application_id,
 jsonb_build_object('purpose',p_purpose_key,'expires_at',p_expires_at));
 RETURN v_grant_id;
END $$;

-- Consultant engagement invitations can be accepted or declined only by the invited consultant.
CREATE OR REPLACE FUNCTION security.is_consultant_engaged_for_job(p_job_id uuid,p_tenant_id uuid,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,sourcing,recruitment AS $$
 SELECT EXISTS(SELECT 1 FROM sourcing.sourcing_request sr JOIN sourcing.consultant_engagement e ON e.sourcing_request_id=sr.id
  WHERE sr.job_requirement_id=p_job_id AND sr.tenant_id=p_tenant_id AND e.tenant_id=p_tenant_id
   AND e.consultant_user_id=p_user_id AND e.engagement_status_key='engagement_status.accepted' AND e.accepted_at IS NOT NULL)
$$;
CREATE POLICY job_accepted_consultant_read ON recruitment.job_requirement FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_consultant_engaged_for_job(id,tenant_id));
CREATE POLICY sourcing_request_consultant_read ON sourcing.sourcing_request FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND EXISTS(SELECT 1 FROM sourcing.consultant_engagement e
  WHERE e.sourcing_request_id=sourcing_request.id AND e.consultant_user_id=security.current_user_id()));
CREATE POLICY engagement_consultant_respond ON sourcing.consultant_engagement FOR UPDATE
 USING(consultant_user_id=security.current_user_id() AND engagement_status_key='engagement_status.invited')
 WITH CHECK(consultant_user_id=security.current_user_id() AND engagement_status_key IN ('engagement_status.accepted','engagement_status.declined'));
CREATE OR REPLACE FUNCTION sourcing.respond_to_engagement(p_engagement_id uuid,p_accept boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,sourcing,recruitment,security AS $$
DECLARE v_eng sourcing.consultant_engagement%ROWTYPE; v_open boolean;
BEGIN
 SELECT * INTO v_eng FROM sourcing.consultant_engagement WHERE id=p_engagement_id FOR UPDATE;
 IF NOT FOUND OR v_eng.consultant_user_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Consultant engagement not found for current user'; END IF;
 IF v_eng.engagement_status_key<>'engagement_status.invited' THEN RAISE EXCEPTION 'Engagement is no longer awaiting response'; END IF;
 SELECT j.open_to_consultants AND sr.request_status_key='sourcing_request_status.open' INTO v_open
 FROM sourcing.sourcing_request sr JOIN recruitment.job_requirement j ON j.id=sr.job_requirement_id WHERE sr.id=v_eng.sourcing_request_id;
 IF p_accept AND coalesce(v_open,false)=false THEN RAISE EXCEPTION 'This job is no longer open to consultants'; END IF;
 UPDATE sourcing.consultant_engagement SET engagement_status_key=CASE WHEN p_accept THEN 'engagement_status.accepted' ELSE 'engagement_status.declined' END,
  responded_at=now(),accepted_at=CASE WHEN p_accept THEN now() ELSE NULL END WHERE id=p_engagement_id;
 INSERT INTO security.audit_event(actor_user_id,tenant_id,action_code,resource_type,resource_id)
 VALUES(security.current_user_id(),v_eng.tenant_id,CASE WHEN p_accept THEN 'consultant.engagement.accepted' ELSE 'consultant.engagement.declined' END,'consultant_engagement',p_engagement_id);
END $$;

-- Sourcing and profile access event logs are restricted to their participants/tenant administrators.
ALTER TABLE sourcing.outreach_event ENABLE ROW LEVEL SECURITY;
CREATE POLICY outreach_actor_or_tenant_admin ON sourcing.outreach_event FOR SELECT
 USING(actor_user_id=security.current_user_id() OR (tenant_id=security.current_tenant_id() AND
  (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin'))));
CREATE POLICY outreach_actor_insert ON sourcing.outreach_event FOR INSERT
 WITH CHECK(actor_user_id=security.current_user_id() AND tenant_id=security.current_tenant_id());
ALTER TABLE recruitment.profile_access_event ENABLE ROW LEVEL SECURITY;
CREATE POLICY profile_access_candidate_or_admin_read ON recruitment.profile_access_event FOR SELECT
 USING(security.owns_candidate_profile(candidate_profile_id) OR (tenant_id=security.current_tenant_id() AND
  (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin'))));

-- The application-facing API uses the explicit grant and response functions, not direct table writes for these operations.
