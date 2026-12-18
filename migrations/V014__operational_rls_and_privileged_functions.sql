-- A gig worker is also a person-level actor and may browse public gig requests without being a tenant member.
CREATE OR REPLACE FUNCTION security.is_gig_worker_account(p_user_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,gig AS $$
 SELECT EXISTS(SELECT 1 FROM gig.gig_worker_profile g WHERE g.user_account_id=p_user_id AND g.worker_status_key='gig_worker_status.active')
$$;
CREATE OR REPLACE FUNCTION security.set_request_context(p_user_id uuid,p_tenant_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,security AS $$
BEGIN
 IF p_user_id IS NULL THEN RAISE EXCEPTION 'Authenticated user context is required'; END IF;
 IF p_tenant_id IS NOT NULL AND NOT security.is_tenant_member(p_tenant_id,p_user_id)
    AND NOT security.is_candidate_account(p_user_id) AND NOT security.is_gig_worker_account(p_user_id)
    AND NOT EXISTS(SELECT 1 FROM security.platform_role_grant pg JOIN security.role_definition rd ON rd.id=pg.role_definition_id
                   WHERE pg.user_account_id=p_user_id AND pg.revoked_at IS NULL AND rd.role_code='platform_admin')
 THEN RAISE EXCEPTION 'User is not authorised for requested tenant context'; END IF;
 PERFORM set_config('app.user_id',p_user_id::text,true);
 PERFORM set_config('app.tenant_id',coalesce(p_tenant_id::text,''),true);
END $$;

-- Application event and questionnaire tables inherit visibility from their parent application/job.
ALTER TABLE recruitment.application_status_event ENABLE ROW LEVEL SECURITY;
CREATE POLICY application_event_parent_visibility ON recruitment.application_status_event FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.application a WHERE a.id=application_id));
ALTER TABLE recruitment.job_skill ENABLE ROW LEVEL SECURITY;
CREATE POLICY job_skill_parent_visibility ON recruitment.job_skill FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.job_requirement j WHERE j.id=job_requirement_id));
ALTER TABLE recruitment.job_questionnaire ENABLE ROW LEVEL SECURITY;
CREATE POLICY questionnaire_job_visibility ON recruitment.job_questionnaire FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.job_requirement j WHERE j.id=job_requirement_id));
ALTER TABLE recruitment.questionnaire_question ENABLE ROW LEVEL SECURITY;
CREATE POLICY question_parent_visibility ON recruitment.questionnaire_question FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.job_questionnaire q JOIN recruitment.job_requirement j ON j.id=q.job_requirement_id WHERE q.id=questionnaire_id));
ALTER TABLE recruitment.question_option ENABLE ROW LEVEL SECURITY;
CREATE POLICY question_option_parent_visibility ON recruitment.question_option FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.questionnaire_question q JOIN recruitment.job_questionnaire jq ON jq.id=q.questionnaire_id
  JOIN recruitment.job_requirement j ON j.id=jq.job_requirement_id WHERE q.id=question_id));
ALTER TABLE recruitment.application_answer ENABLE ROW LEVEL SECURITY;
CREATE POLICY application_answer_parent_visibility ON recruitment.application_answer FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.application a WHERE a.id=application_id));
CREATE POLICY application_answer_candidate_insert ON recruitment.application_answer FOR INSERT
 WITH CHECK(EXISTS(SELECT 1 FROM recruitment.application a JOIN profile.candidate_profile cp ON cp.id=a.candidate_profile_id
  WHERE a.id=application_id AND cp.user_account_id=security.current_user_id() AND a.application_status_key='application_status.applied'));
ALTER TABLE recruitment.application_answer_option ENABLE ROW LEVEL SECURITY;
CREATE POLICY application_answer_option_parent_visibility ON recruitment.application_answer_option FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.application_answer aa WHERE aa.id=application_answer_id));
CREATE POLICY application_answer_option_candidate_insert ON recruitment.application_answer_option FOR INSERT
 WITH CHECK(EXISTS(SELECT 1 FROM recruitment.application_answer aa JOIN recruitment.application a ON a.id=aa.application_id
  JOIN profile.candidate_profile cp ON cp.id=a.candidate_profile_id
  WHERE aa.id=application_answer_id AND cp.user_account_id=security.current_user_id() AND a.application_status_key='application_status.applied'));
ALTER TABLE recruitment.saved_job ENABLE ROW LEVEL SECURITY;
CREATE POLICY saved_job_candidate_owner ON recruitment.saved_job FOR ALL
 USING(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id()))
 WITH CHECK(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id()));
ALTER TABLE recruitment.application_visibility_grant ENABLE ROW LEVEL SECURITY;
CREATE POLICY application_visibility_tenant_read ON recruitment.application_visibility_grant FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));

-- Candidate-owned consent and activity history.
ALTER TABLE identity.consent_record ENABLE ROW LEVEL SECURITY;
CREATE POLICY consent_record_owner ON identity.consent_record FOR SELECT
 USING(user_account_id=security.current_user_id());
CREATE POLICY consent_record_insert_owner ON identity.consent_record FOR INSERT
 WITH CHECK(user_account_id=security.current_user_id());
ALTER TABLE profile.job_search_event ENABLE ROW LEVEL SECURITY;
CREATE POLICY job_search_event_owner ON profile.job_search_event FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
ALTER TABLE profile.candidate_activity_event ENABLE ROW LEVEL SECURITY;
CREATE POLICY candidate_activity_owner ON profile.candidate_activity_event FOR SELECT
 USING(user_account_id=security.current_user_id() OR security.owns_candidate_profile(candidate_profile_id));

-- Gig worker and requester visibility. The worker may read their own submitted applications/assignments.
ALTER TABLE gig.gig_worker_profile ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_worker_profile_self ON gig.gig_worker_profile FOR ALL
 USING(user_account_id=security.current_user_id()) WITH CHECK(user_account_id=security.current_user_id());
CREATE POLICY gig_worker_profile_public_read ON gig.gig_worker_profile FOR SELECT USING(worker_status_key='gig_worker_status.active');
ALTER TABLE gig.gig_service_offering ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_service_public_read ON gig.gig_service_offering FOR SELECT USING(is_active);
CREATE POLICY gig_service_worker_write ON gig.gig_service_offering FOR ALL
 USING(EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()))
 WITH CHECK(EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()));
ALTER TABLE gig.worker_availability ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_availability_worker_owner ON gig.worker_availability FOR ALL
 USING(EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()))
 WITH CHECK(EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()));
CREATE POLICY gig_request_open_worker_read ON gig.gig_request FOR SELECT
 USING(request_status_key='gig_request_status.open' AND security.is_gig_worker_account(security.current_user_id()));
DROP POLICY gig_application_tenant_scope ON gig.gig_application;
CREATE POLICY gig_application_worker_or_tenant_read ON gig.gig_application FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id)
  OR EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()));
CREATE POLICY gig_application_worker_insert ON gig.gig_application FOR INSERT
 WITH CHECK(tenant_id=security.current_tenant_id() AND application_status_key='gig_application_status.applied'
  AND EXISTS(SELECT 1 FROM gig.gig_request r WHERE r.id=gig_request_id AND r.tenant_id=gig_application.tenant_id AND r.request_status_key='gig_request_status.open')
  AND EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()));
CREATE POLICY gig_application_tenant_update ON gig.gig_application FOR UPDATE
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
DROP POLICY gig_assignment_tenant_scope ON gig.gig_assignment;
CREATE POLICY gig_assignment_worker_or_tenant_read ON gig.gig_assignment FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id)
  OR EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()));
CREATE POLICY gig_assignment_tenant_write ON gig.gig_assignment FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
ALTER TABLE gig.external_fulfilment_reference ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_fulfilment_participant_read ON gig.external_fulfilment_reference FOR SELECT
 USING(EXISTS(SELECT 1 FROM gig.gig_assignment ga WHERE ga.id=gig_assignment_id AND
  (ga.tenant_id=security.current_tenant_id() AND security.is_tenant_member(ga.tenant_id)
   OR EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=ga.gig_worker_profile_id AND gw.user_account_id=security.current_user_id()))));

-- Replace invoker functions with guarded SECURITY DEFINER functions so app roles cannot write ledger/session rows directly.
CREATE OR REPLACE FUNCTION billing.debit_wallet(p_wallet_id uuid,p_amount numeric,p_idempotency_key text,p_request_hash text,p_actor_id uuid,p_reference_type text DEFAULT NULL,p_reference_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,billing,security AS $$
DECLARE v_wallet billing.wallet%ROWTYPE; v_entry uuid; v_existing billing.wallet_ledger_entry%ROWTYPE;
BEGIN
 IF p_actor_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Actor context mismatch'; END IF;
 IF p_amount <= 0 THEN RAISE EXCEPTION 'Debit amount must be positive'; END IF;
 SELECT * INTO v_wallet FROM billing.wallet WHERE id=p_wallet_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Wallet not found' USING ERRCODE='P0002'; END IF;
 IF NOT (security.has_tenant_role(v_wallet.tenant_id,'tenant_admin') OR security.has_tenant_role(v_wallet.tenant_id,'billing_admin') OR security.has_tenant_role(v_wallet.tenant_id,'recruiter')) THEN RAISE EXCEPTION 'Wallet debit permission denied'; END IF;
 SELECT * INTO v_existing FROM billing.wallet_ledger_entry WHERE wallet_id=p_wallet_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN IF v_existing.request_hash<>p_request_hash THEN RAISE EXCEPTION 'Idempotency key reused with different request'; END IF; RETURN v_existing.id; END IF;
 IF v_wallet.wallet_status_key<>'wallet_status.active' OR v_wallet.available_balance<p_amount THEN RAISE EXCEPTION 'Wallet unavailable or insufficient balance'; END IF;
 UPDATE billing.wallet SET available_balance=available_balance-p_amount,updated_at=now() WHERE id=p_wallet_id;
 INSERT INTO billing.wallet_ledger_entry(wallet_id,entry_type_key,amount,balance_after,idempotency_key,request_hash,reference_type,reference_id,created_by)
 VALUES(p_wallet_id,'wallet_entry_type.debit',-p_amount,v_wallet.available_balance-p_amount,p_idempotency_key,p_request_hash,p_reference_type,p_reference_id,p_actor_id)
 RETURNING id INTO v_entry;
 RETURN v_entry;
END $$;
CREATE OR REPLACE FUNCTION billing.credit_wallet(p_wallet_id uuid,p_amount numeric,p_idempotency_key text,p_request_hash text,p_actor_id uuid,p_reference_type text DEFAULT NULL,p_reference_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,billing,security AS $$
DECLARE v_wallet billing.wallet%ROWTYPE; v_entry uuid; v_existing billing.wallet_ledger_entry%ROWTYPE;
BEGIN
 IF p_actor_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Actor context mismatch'; END IF;
 IF p_amount <= 0 THEN RAISE EXCEPTION 'Credit amount must be positive'; END IF;
 SELECT * INTO v_wallet FROM billing.wallet WHERE id=p_wallet_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Wallet not found' USING ERRCODE='P0002'; END IF;
 IF NOT (security.has_tenant_role(v_wallet.tenant_id,'tenant_admin') OR security.has_tenant_role(v_wallet.tenant_id,'billing_admin')) THEN RAISE EXCEPTION 'Wallet credit permission denied'; END IF;
 SELECT * INTO v_existing FROM billing.wallet_ledger_entry WHERE wallet_id=p_wallet_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN IF v_existing.request_hash<>p_request_hash THEN RAISE EXCEPTION 'Idempotency key reused with different request'; END IF; RETURN v_existing.id; END IF;
 UPDATE billing.wallet SET available_balance=available_balance+p_amount,updated_at=now() WHERE id=p_wallet_id;
 INSERT INTO billing.wallet_ledger_entry(wallet_id,entry_type_key,amount,balance_after,idempotency_key,request_hash,reference_type,reference_id,created_by)
 VALUES(p_wallet_id,'wallet_entry_type.credit',p_amount,v_wallet.available_balance+p_amount,p_idempotency_key,p_request_hash,p_reference_type,p_reference_id,p_actor_id)
 RETURNING id INTO v_entry;
 RETURN v_entry;
END $$;

CREATE OR REPLACE FUNCTION licensing.allocate_seat(p_licence_id uuid,p_tenant_id uuid,p_user_id uuid,p_actor_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,licensing,security AS $$
DECLARE v_lic licensing.licence%ROWTYPE; v_count integer; v_id uuid;
BEGIN
 IF p_actor_id IS DISTINCT FROM security.current_user_id() OR NOT (security.has_tenant_role(p_tenant_id,'tenant_admin') OR security.has_tenant_role(p_tenant_id,'billing_admin')) THEN RAISE EXCEPTION 'Seat allocation permission denied'; END IF;
 SELECT * INTO v_lic FROM licensing.licence WHERE id=p_licence_id AND tenant_id=p_tenant_id FOR UPDATE;
 IF NOT FOUND OR v_lic.licence_status_key<>'licence_status.active' THEN RAISE EXCEPTION 'Active licence not found'; END IF;
 SELECT id INTO v_id FROM licensing.seat_allocation WHERE licence_id=p_licence_id AND user_account_id=p_user_id AND released_at IS NULL;
 IF FOUND THEN RETURN v_id; END IF;
 SELECT count(*) INTO v_count FROM licensing.seat_allocation WHERE licence_id=p_licence_id AND released_at IS NULL;
 IF v_count>=v_lic.maximum_users THEN RAISE EXCEPTION 'Licence seat limit reached'; END IF;
 INSERT INTO licensing.seat_allocation(tenant_id,licence_id,user_account_id,allocated_by) VALUES(p_tenant_id,p_licence_id,p_user_id,p_actor_id) RETURNING id INTO v_id;
 RETURN v_id;
END $$;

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
   WHERE user_account_id=p_user_id AND ended_at IS NULL AND registered_device_id<>v_device;
  IF v_active_devices+1>v_lic.maximum_devices_per_user THEN RAISE EXCEPTION 'Device limit reached'; END IF;
 END IF;
 UPDATE licensing.user_session SET ended_at=now(),end_reason_key='session_end_reason.device_replaced'
 WHERE user_account_id=p_user_id AND registered_device_id=v_device AND ended_at IS NULL;
 INSERT INTO licensing.user_session(user_account_id,registered_device_id,tenant_id,ip_address,user_agent)
 VALUES(p_user_id,v_device,p_tenant_id,p_ip,p_user_agent) RETURNING id INTO v_session;
 RETURN v_session;
END $$;

CREATE OR REPLACE FUNCTION gig.accept_gig_application(p_application_id uuid,p_reviewer_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,gig,security AS $$
DECLARE v_app gig.gig_application%ROWTYPE; v_request gig.gig_request%ROWTYPE; v_assignment_id uuid;
BEGIN
 IF p_reviewer_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Reviewer context mismatch'; END IF;
 SELECT * INTO v_app FROM gig.gig_application WHERE id=p_application_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Gig application not found' USING ERRCODE='P0002'; END IF;
 IF v_app.tenant_id<>security.current_tenant_id() OR NOT (security.has_tenant_role(v_app.tenant_id,'tenant_admin') OR security.has_tenant_role(v_app.tenant_id,'employer_admin')) THEN RAISE EXCEPTION 'Gig acceptance permission denied'; END IF;
 SELECT * INTO v_request FROM gig.gig_request WHERE id=v_app.gig_request_id FOR UPDATE;
 IF v_app.application_status_key<>'gig_application_status.applied' THEN RAISE EXCEPTION 'Application is not pending'; END IF;
 IF v_request.request_status_key<>'gig_request_status.open' OR v_request.accepted_count>=v_request.capacity THEN RAISE EXCEPTION 'Gig request is not available'; END IF;
 UPDATE gig.gig_request SET accepted_count=accepted_count+1,updated_at=now() WHERE id=v_request.id;
 INSERT INTO gig.gig_assignment(tenant_id,gig_application_id,gig_worker_profile_id,gig_request_id,start_at,end_at)
 VALUES(v_app.tenant_id,v_app.id,v_app.gig_worker_profile_id,v_request.id,v_request.start_at,v_request.end_at) RETURNING id INTO v_assignment_id;
 UPDATE gig.gig_application SET application_status_key='gig_application_status.accepted',reviewed_at=now(),reviewed_by=p_reviewer_id WHERE id=v_app.id;
 RETURN v_assignment_id;
END $$;

-- Wallet and billing tables are readable only by tenant administrators/billing administrators.
DROP POLICY wallet_tenant_admin ON billing.wallet;
CREATE POLICY wallet_billing_read ON billing.wallet FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')));
CREATE POLICY wallet_billing_write ON billing.wallet FOR UPDATE
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')));
DROP POLICY wallet_ledger_tenant_scope ON billing.wallet_ledger_entry;
CREATE POLICY wallet_ledger_billing_read ON billing.wallet_ledger_entry FOR SELECT
 USING(EXISTS(SELECT 1 FROM billing.wallet w WHERE w.id=wallet_id AND w.tenant_id=security.current_tenant_id()
  AND (security.has_tenant_role(w.tenant_id,'tenant_admin') OR security.has_tenant_role(w.tenant_id,'billing_admin'))));
DROP POLICY licence_tenant_admin ON licensing.licence;
CREATE POLICY licence_billing_access ON licensing.licence FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')));
DROP POLICY seat_allocation_tenant_scope ON licensing.seat_allocation;
CREATE POLICY seat_allocation_user_or_admin ON licensing.seat_allocation FOR SELECT
 USING(user_account_id=security.current_user_id() OR (tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin'))));

-- User-owned notifications and support tickets.
ALTER TABLE communication.notification_preference ENABLE ROW LEVEL SECURITY;
CREATE POLICY notification_preference_owner ON communication.notification_preference FOR ALL
 USING(user_account_id=security.current_user_id()) WITH CHECK(user_account_id=security.current_user_id());
ALTER TABLE communication.notification_delivery ENABLE ROW LEVEL SECURITY;
CREATE POLICY notification_delivery_owner ON communication.notification_delivery FOR SELECT
 USING(user_account_id=security.current_user_id());
ALTER TABLE support.support_ticket ENABLE ROW LEVEL SECURITY;
CREATE POLICY support_ticket_requester_read ON support.support_ticket FOR SELECT
 USING(requester_user_id=security.current_user_id() OR assigned_to_user_id=security.current_user_id()
  OR (tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin')));
CREATE POLICY support_ticket_requester_insert ON support.support_ticket FOR INSERT WITH CHECK(requester_user_id=security.current_user_id() AND (tenant_id IS NULL OR tenant_id=security.current_tenant_id()));
CREATE POLICY support_ticket_requester_update ON support.support_ticket FOR UPDATE
 USING(requester_user_id=security.current_user_id() OR assigned_to_user_id=security.current_user_id())
 WITH CHECK(requester_user_id=security.current_user_id() OR assigned_to_user_id=security.current_user_id());
ALTER TABLE support.faq_article ENABLE ROW LEVEL SECURITY;
CREATE POLICY faq_published_read ON support.faq_article FOR SELECT USING(is_published);

-- Platform admins may inspect globally-scoped payment/subscription metadata only during an active break-glass session.
CREATE POLICY wallet_platform_read ON billing.wallet FOR SELECT USING(security.platform_access_active());
CREATE POLICY licence_platform_read ON licensing.licence FOR SELECT USING(security.platform_access_active());
