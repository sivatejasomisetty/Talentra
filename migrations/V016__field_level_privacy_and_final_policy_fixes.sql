-- Candidate-approved discovery is available as a safe summary. PII/contact columns stay behind separate permission checks.
CREATE POLICY candidate_discoverable_summary_read ON profile.candidate_profile FOR SELECT
 USING(profile_visibility_key IN ('profile_visibility.discoverable','profile_visibility.public')
   AND security.is_tenant_member(security.current_tenant_id())
   AND (security.has_tenant_role(security.current_tenant_id(),'tenant_admin')
     OR security.has_tenant_role(security.current_tenant_id(),'employer_admin')
     OR security.has_tenant_role(security.current_tenant_id(),'recruiter')
     OR security.has_tenant_role(security.current_tenant_id(),'consultant')
     OR security.has_tenant_role(security.current_tenant_id(),'placement_officer'))
   AND NOT security.is_blocked_from_candidate(id));
CREATE VIEW profile.v_candidate_discovery WITH (security_invoker=true) AS
SELECT id,full_name,headline,summary,current_country_code,current_city_name,total_experience_months,
       profile_visibility_key,profile_completion_score,preferred_language,updated_at
FROM profile.candidate_profile
WHERE deleted_at IS NULL AND profile_status_key='profile_status.active'
 AND profile_visibility_key IN ('profile_visibility.discoverable','profile_visibility.public');

-- Candidate self insert and candidate self withdrawal; job owner/recruiter update rules remain separate.
CREATE POLICY candidate_self_insert ON profile.candidate_profile FOR INSERT
 WITH CHECK(user_account_id=security.current_user_id());
CREATE POLICY application_candidate_withdraw ON recruitment.application FOR UPDATE
 USING(candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
   AND application_status_key IN ('application_status.applied','application_status.screening','application_status.shortlisted','application_status.interview','application_status.offered'))
 WITH CHECK(candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
   AND application_status_key='application_status.withdrawn');

-- Tenant administrators and employer admins own gig requests and favourites/blacklists.
DROP POLICY gig_request_tenant_write ON gig.gig_request;
CREATE POLICY gig_request_tenant_write ON gig.gig_request FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
DROP POLICY gig_worker_list_tenant_scope ON gig.worker_list_entry;
CREATE POLICY gig_worker_list_admin_scope ON gig.worker_list_entry FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));

-- Payment and invoice data are finance-restricted, not visible to every tenant member.
DROP POLICY payment_order_tenant_scope ON billing.payment_order;
CREATE POLICY payment_order_billing_read ON billing.payment_order FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')));
DROP POLICY invoice_tenant_scope ON billing.invoice;
CREATE POLICY invoice_billing_read ON billing.invoice FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')));
DROP POLICY refund_tenant_scope ON billing.refund;
CREATE POLICY refund_billing_read ON billing.refund FOR SELECT
 USING(EXISTS(SELECT 1 FROM billing.payment_order po WHERE po.id=payment_order_id AND po.tenant_id=security.current_tenant_id()
  AND (security.has_tenant_role(po.tenant_id,'tenant_admin') OR security.has_tenant_role(po.tenant_id,'billing_admin'))));

-- Restrict organisation locations to organisation administrators.
DROP POLICY organisation_location_tenant ON organisation.organisation_location;
CREATE POLICY organisation_location_admin ON organisation.organisation_location FOR ALL
 USING(EXISTS(SELECT 1 FROM organisation.organisation o WHERE o.id=organisation_id AND o.tenant_id=security.current_tenant_id()
  AND (security.has_tenant_role(o.tenant_id,'tenant_admin') OR security.has_tenant_role(o.tenant_id,'employer_admin'))))
 WITH CHECK(EXISTS(SELECT 1 FROM organisation.organisation o WHERE o.id=organisation_id AND o.tenant_id=security.current_tenant_id()
  AND (security.has_tenant_role(o.tenant_id,'tenant_admin') OR security.has_tenant_role(o.tenant_id,'employer_admin'))));

-- Device limit is per user within the licence/tenant being authenticated, not across unrelated tenant contracts.
CREATE OR REPLACE FUNCTION licensing.open_user_session(p_user_id uuid,p_tenant_id uuid,p_device_hash char(64),p_device_type_key text,p_device_name text,p_ip inet,p_user_agent text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,licensing,security,identity AS $$
DECLARE v_lic licensing.licence%ROWTYPE; v_device uuid; v_session uuid; v_active_devices integer;
BEGIN
 IF p_user_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Session user context mismatch'; END IF;
 IF p_tenant_id IS NOT NULL THEN
  IF NOT security.is_tenant_member(p_tenant_id,p_user_id) THEN RAISE EXCEPTION 'User is not a tenant member'; END IF;
  SELECT l.* INTO v_lic FROM licensing.licence l WHERE l.tenant_id=p_tenant_id AND l.licence_status_key='licence_status.active'
   ORDER BY l.created_at DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No active licence for tenant'; END IF;
  IF NOT EXISTS(SELECT 1 FROM licensing.seat_allocation s WHERE s.licence_id=v_lic.id AND s.user_account_id=p_user_id AND s.released_at IS NULL)
   THEN RAISE EXCEPTION 'No active seat assigned to user'; END IF;
 END IF;
 INSERT INTO licensing.registered_device(user_account_id,device_fingerprint_hash,device_type_key,device_name)
 VALUES(p_user_id,p_device_hash,p_device_type_key,p_device_name)
 ON CONFLICT(user_account_id,device_fingerprint_hash) DO UPDATE SET last_seen_at=now(),revoked_at=NULL RETURNING id INTO v_device;
 IF p_tenant_id IS NOT NULL THEN
  SELECT count(DISTINCT registered_device_id) INTO v_active_devices FROM licensing.user_session
   WHERE user_account_id=p_user_id AND tenant_id=p_tenant_id AND ended_at IS NULL AND registered_device_id<>v_device;
  IF v_active_devices+1>v_lic.maximum_devices_per_user THEN RAISE EXCEPTION 'Device limit reached'; END IF;
 END IF;
 UPDATE licensing.user_session SET ended_at=now(),end_reason_key='session_end_reason.device_replaced'
 WHERE user_account_id=p_user_id AND tenant_id IS NOT DISTINCT FROM p_tenant_id AND registered_device_id=v_device AND ended_at IS NULL;
 INSERT INTO licensing.user_session(user_account_id,registered_device_id,tenant_id,ip_address,user_agent)
 VALUES(p_user_id,v_device,p_tenant_id,p_ip,p_user_agent) RETURNING id INTO v_session;
 RETURN v_session;
END $$;

-- RLS support for worker list visibility and privacy contact details.
CREATE POLICY gig_request_platform_discovery_read ON gig.gig_request FOR SELECT
 USING(request_status_key='gig_request_status.open' AND security.is_gig_worker_account(security.current_user_id()));

CREATE POLICY profile_access_event_authorized_insert ON recruitment.profile_access_event FOR INSERT
 WITH CHECK(actor_user_id=security.current_user_id() AND (security.owns_candidate_profile(candidate_profile_id) OR security.can_access_candidate_profile(candidate_profile_id)));
