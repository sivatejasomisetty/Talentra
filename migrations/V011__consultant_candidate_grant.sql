-- A candidate submitted through an accepted consultant engagement becomes visible to the engaged hiring tenant.
CREATE OR REPLACE FUNCTION sourcing.grant_sourced_candidate_access()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,sourcing,profile AS $$
DECLARE v_tenant_id uuid; v_organisation_id uuid; v_actor_id uuid;
BEGIN
 v_actor_id := coalesce(NEW.created_by, nullif(current_setting('app.user_id',true),'')::uuid);
 SELECT e.tenant_id,j.organisation_id INTO v_tenant_id,v_organisation_id
 FROM sourcing.consultant_engagement e JOIN sourcing.sourcing_request sr ON sr.id=e.sourcing_request_id
 JOIN recruitment.job_requirement j ON j.id=sr.job_requirement_id
 WHERE e.id=NEW.consultant_engagement_id AND e.consultant_user_id=v_actor_id
   AND e.engagement_status_key='engagement_status.accepted' AND e.accepted_at IS NOT NULL;
 IF v_tenant_id IS NULL OR v_tenant_id <> NEW.tenant_id THEN RAISE EXCEPTION 'Sourcing candidate requires an accepted engagement owned by the current consultant'; END IF;
 IF EXISTS(SELECT 1 FROM profile.blocked_party b WHERE b.candidate_profile_id=NEW.candidate_profile_id AND b.revoked_at IS NULL
   AND (b.blocked_organisation_id=v_organisation_id OR b.blocked_user_account_id=v_actor_id)) THEN
   RAISE EXCEPTION 'Candidate has blocked this employer or consultant';
 END IF;
 INSERT INTO profile.candidate_access_grant(candidate_profile_id,tenant_id,purpose_key,granted_by)
 VALUES(NEW.candidate_profile_id,NEW.tenant_id,'grant_purpose.sourcing',v_actor_id)
 ON CONFLICT(candidate_profile_id,tenant_id,purpose_key) WHERE revoked_at IS NULL DO NOTHING;
 RETURN NEW;
END $$;
-- created_by is populated by the API; if omitted, the trigger resolves the trusted user context.
ALTER TABLE sourcing.sourced_candidate ADD COLUMN created_by uuid REFERENCES identity.user_account(id);
CREATE TRIGGER trg_sourced_candidate_profile_access AFTER INSERT ON sourcing.sourced_candidate
 FOR EACH ROW EXECUTE FUNCTION sourcing.grant_sourced_candidate_access();
