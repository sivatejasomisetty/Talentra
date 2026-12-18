-- Consent, verification, and source-system reconciliation records.
CREATE TABLE identity.consent_record (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    purpose_code varchar(100) NOT NULL, jurisdiction_country_code char(2) REFERENCES master.country(country_code),
    policy_version varchar(80) NOT NULL, consented boolean NOT NULL, captured_at timestamptz NOT NULL DEFAULT now(),
    revoked_at timestamptz, capture_channel varchar(80), evidence_reference varchar(180), metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
    CHECK(revoked_at IS NULL OR revoked_at>=captured_at)
);
CREATE INDEX idx_consent_user_purpose_time ON identity.consent_record(user_account_id,purpose_code,captured_at DESC);
CREATE TABLE identity.identity_verification (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    provider_code varchar(80) NOT NULL, verification_type varchar(80) NOT NULL,
    provider_subject_token varchar(255) NOT NULL, verification_status_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    verified_at timestamptz, expires_at timestamptz, created_at timestamptz NOT NULL DEFAULT now(), metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
    UNIQUE(provider_code,provider_subject_token)
);
CREATE TABLE organisation.verification_event (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), organisation_id uuid NOT NULL REFERENCES organisation.organisation(id) ON DELETE RESTRICT,
    provider_code varchar(80) NOT NULL, verification_type varchar(80) NOT NULL,
    provider_reference_token varchar(255) NOT NULL, verification_status_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    checked_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz, metadata jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_org_verification_latest ON organisation.verification_event(organisation_id,checked_at DESC);

CREATE TABLE integration.external_record_map (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), source_system varchar(80) NOT NULL, entity_type varchar(80) NOT NULL,
    source_record_id varchar(180) NOT NULL, internal_record_id uuid NOT NULL,
    sync_direction varchar(20) NOT NULL CHECK(sync_direction IN ('inbound','outbound','bidirectional')),
    source_updated_at timestamptz, last_synced_at timestamptz, source_payload_hash char(64),
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE(source_system,entity_type,source_record_id), UNIQUE(source_system,entity_type,internal_record_id)
);
CREATE TABLE integration.sync_conflict (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, source_system varchar(80) NOT NULL,
    entity_type varchar(80) NOT NULL, source_record_id varchar(180) NOT NULL,
    internal_record_id uuid, conflict_type varchar(80) NOT NULL, source_payload jsonb NOT NULL,
    internal_snapshot jsonb NOT NULL, resolution_code varchar(80), resolved_by uuid REFERENCES identity.user_account(id),
    detected_at timestamptz NOT NULL DEFAULT now(), resolved_at timestamptz
);
CREATE INDEX idx_sync_conflict_open ON integration.sync_conflict(source_system,detected_at) WHERE resolved_at IS NULL;
CREATE TABLE integration.sync_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, source_system varchar(80) NOT NULL,
    entity_type varchar(80) NOT NULL, source_record_id varchar(180), direction varchar(20) NOT NULL,
    outcome_code varchar(60) NOT NULL, occurred_at timestamptz NOT NULL DEFAULT now(), details jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_sync_event_source_time ON integration.sync_event(source_system,occurred_at DESC);

CREATE TABLE profile.job_search_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, candidate_profile_id uuid REFERENCES profile.candidate_profile(id) ON DELETE SET NULL,
    query_text varchar(500), filters jsonb NOT NULL DEFAULT '{}'::jsonb, result_count integer NOT NULL DEFAULT 0 CHECK(result_count>=0),
    searched_at timestamptz NOT NULL DEFAULT now(), session_id uuid
);
CREATE INDEX idx_job_search_event_candidate_time ON profile.job_search_event(candidate_profile_id,searched_at DESC);
CREATE TABLE profile.candidate_activity_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, candidate_profile_id uuid REFERENCES profile.candidate_profile(id) ON DELETE SET NULL,
    user_account_id uuid REFERENCES identity.user_account(id) ON DELETE SET NULL, activity_code varchar(80) NOT NULL,
    occurred_at timestamptz NOT NULL DEFAULT now(), metadata jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_candidate_activity_candidate_time ON profile.candidate_activity_event(candidate_profile_id,occurred_at DESC);

-- Time-limited platform break-glass access. It permits workspace oversight but not raw candidate PII by itself.
CREATE TABLE security.platform_access_session (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    reason varchar(500) NOT NULL, request_id varchar(100), started_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL DEFAULT (now()+interval '30 minutes'), ended_at timestamptz,
    CHECK(expires_at>started_at), CHECK(ended_at IS NULL OR ended_at>=started_at)
);
CREATE INDEX idx_platform_access_user_active ON security.platform_access_session(user_account_id,expires_at DESC) WHERE ended_at IS NULL;
CREATE OR REPLACE FUNCTION security.platform_access_active()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,security AS $$
 SELECT EXISTS(SELECT 1 FROM security.platform_access_session s
  WHERE s.id=nullif(current_setting('app.platform_access_session_id',true),'')::uuid
    AND s.user_account_id=security.current_user_id() AND s.ended_at IS NULL AND s.expires_at>now())
$$;
CREATE OR REPLACE FUNCTION security.open_platform_access(p_reason text,p_request_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,security,identity AS $$
DECLARE v_id uuid;
BEGIN
 IF p_reason IS NULL OR length(trim(p_reason))<12 THEN RAISE EXCEPTION 'A meaningful break-glass reason (at least 12 characters) is required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM security.platform_role_grant pg JOIN security.role_definition rd ON rd.id=pg.role_definition_id
   WHERE pg.user_account_id=security.current_user_id() AND pg.revoked_at IS NULL AND rd.role_code='platform_admin')
 THEN RAISE EXCEPTION 'Platform administrator role required'; END IF;
 INSERT INTO security.platform_access_session(user_account_id,reason,request_id)
 VALUES(security.current_user_id(),p_reason,p_request_id) RETURNING id INTO v_id;
 PERFORM set_config('app.platform_access_session_id',v_id::text,true);
 INSERT INTO security.audit_event(actor_user_id,action_code,resource_type,resource_id,request_id,metadata)
 VALUES(security.current_user_id(),'platform.break_glass.open','platform_access_session',v_id,p_request_id,jsonb_build_object('reason',p_reason));
 RETURN v_id;
END $$;
CREATE OR REPLACE FUNCTION security.close_platform_access()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,security AS $$
DECLARE v_id uuid;
BEGIN
 v_id:=nullif(current_setting('app.platform_access_session_id',true),'')::uuid;
 IF v_id IS NOT NULL THEN
  UPDATE security.platform_access_session SET ended_at=now() WHERE id=v_id AND user_account_id=security.current_user_id() AND ended_at IS NULL;
  INSERT INTO security.audit_event(actor_user_id,action_code,resource_type,resource_id)
  VALUES(security.current_user_id(),'platform.break_glass.close','platform_access_session',v_id);
 END IF;
 PERFORM set_config('app.platform_access_session_id','',true);
END $$;

-- Candidate PII access requires both a tenant-purpose grant AND the correct relationship to the candidate.
CREATE OR REPLACE FUNCTION security.can_access_candidate_profile(p_candidate_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,security,tenant,recruitment,sourcing,profile AS $$
 SELECT security.is_tenant_member(security.current_tenant_id())
   AND security.has_candidate_grant(p_candidate_id,security.current_tenant_id())
   AND NOT security.is_blocked_from_candidate(p_candidate_id)
   AND (
     security.has_tenant_role(security.current_tenant_id(),'tenant_admin')
     OR security.has_tenant_role(security.current_tenant_id(),'employer_admin')
     OR (security.has_tenant_role(security.current_tenant_id(),'placement_officer'))
     OR (security.has_tenant_role(security.current_tenant_id(),'recruiter') AND EXISTS(
        SELECT 1 FROM recruitment.application a JOIN recruitment.job_team_member tm ON tm.job_requirement_id=a.job_requirement_id
        WHERE a.candidate_profile_id=p_candidate_id AND a.tenant_id=security.current_tenant_id()
          AND tm.tenant_id=security.current_tenant_id() AND tm.user_account_id=security.current_user_id() AND tm.revoked_at IS NULL))
     OR (security.has_tenant_role(security.current_tenant_id(),'consultant') AND EXISTS(
        SELECT 1 FROM sourcing.sourced_candidate sc JOIN sourcing.consultant_engagement e ON e.id=sc.consultant_engagement_id
        WHERE sc.candidate_profile_id=p_candidate_id AND sc.tenant_id=security.current_tenant_id()
          AND e.consultant_user_id=security.current_user_id() AND e.engagement_status_key='engagement_status.accepted' AND e.accepted_at IS NOT NULL))
   )
$$;

DROP POLICY candidate_tenant_grant_read ON profile.candidate_profile;
CREATE POLICY candidate_tenant_relationship_read ON profile.candidate_profile FOR SELECT
 USING(security.can_access_candidate_profile(id));
DROP POLICY candidate_contact_self_or_grant ON profile.candidate_contact;
CREATE POLICY candidate_contact_self_or_relationship ON profile.candidate_contact FOR SELECT
 USING(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id())
 OR (visibility_key='visibility.granted' AND security.can_access_candidate_profile(candidate_profile_id)));

DROP POLICY candidate_education_grant_read ON profile.candidate_education;
CREATE POLICY candidate_education_relationship_read ON profile.candidate_education FOR SELECT USING(security.can_access_candidate_profile(candidate_profile_id));
DROP POLICY candidate_experience_grant_read ON profile.candidate_experience;
CREATE POLICY candidate_experience_relationship_read ON profile.candidate_experience FOR SELECT USING(security.can_access_candidate_profile(candidate_profile_id));
DROP POLICY candidate_skill_grant_read ON profile.candidate_skill;
CREATE POLICY candidate_skill_relationship_read ON profile.candidate_skill FOR SELECT USING(security.can_access_candidate_profile(candidate_profile_id));
DROP POLICY candidate_language_grant_read ON profile.candidate_language;
CREATE POLICY candidate_language_relationship_read ON profile.candidate_language FOR SELECT USING(security.can_access_candidate_profile(candidate_profile_id));
DROP POLICY candidate_project_grant_read ON profile.candidate_project;
CREATE POLICY candidate_project_relationship_read ON profile.candidate_project FOR SELECT USING(security.can_access_candidate_profile(candidate_profile_id));
DROP POLICY resume_document_grant_read ON profile.resume_document;
CREATE POLICY resume_document_relationship_read ON profile.resume_document FOR SELECT
 USING(document_status_key='document_status.clean' AND security.can_access_candidate_profile(candidate_profile_id));

-- A university's placement officer sees an employer-owned application only where a separate visibility grant exists.
DROP POLICY application_read_scope ON recruitment.application;
CREATE POLICY application_read_scope ON recruitment.application FOR SELECT
 USING(
   (tenant_id=security.current_tenant_id() AND (
      candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
      OR security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')
      OR security.is_assigned_job_member(job_requirement_id,tenant_id)
   ))
   OR (EXISTS(SELECT 1 FROM recruitment.application_visibility_grant vg WHERE vg.application_id=application.id
        AND vg.tenant_id=security.current_tenant_id() AND vg.revoked_at IS NULL AND (vg.expires_at IS NULL OR vg.expires_at>now()))
       AND security.is_tenant_member(security.current_tenant_id())
       AND (security.has_tenant_role(security.current_tenant_id(),'placement_officer') OR security.has_tenant_role(security.current_tenant_id(),'tenant_admin')))
   OR security.platform_access_active()
 );

-- Platform oversight can read tenant-scoped workspace records only in an audited, time-limited break-glass session.
CREATE POLICY tenant_platform_read ON tenant.tenant FOR SELECT USING(security.platform_access_active());
CREATE POLICY tenant_membership_platform_read ON tenant.tenant_membership FOR SELECT USING(security.platform_access_active());
CREATE POLICY tenant_role_grant_platform_read ON tenant.tenant_role_grant FOR SELECT USING(security.platform_access_active());
CREATE POLICY organisation_platform_read ON organisation.organisation FOR SELECT USING(security.platform_access_active());
CREATE POLICY job_platform_read ON recruitment.job_requirement FOR SELECT USING(security.platform_access_active());
CREATE POLICY application_platform_read ON recruitment.application FOR SELECT USING(security.platform_access_active());
CREATE POLICY gig_request_platform_read ON gig.gig_request FOR SELECT USING(security.platform_access_active());
-- Candidate profile/contact PII is intentionally not included in platform break-glass policies here.

-- FK added after billing is present; profile-access history can now point to the corresponding debit ledger item.
ALTER TABLE recruitment.profile_access_event ADD CONSTRAINT fk_profile_access_credit_ledger
 FOREIGN KEY(credit_ledger_entry_id) REFERENCES billing.wallet_ledger_entry(id) ON DELETE RESTRICT;
