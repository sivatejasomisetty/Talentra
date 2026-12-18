-- Candidate accounts may apply across employer tenants without a tenant membership. Public job reads remain limited to published rows.
CREATE OR REPLACE FUNCTION security.is_candidate_account(p_user_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,profile AS $$
 SELECT EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.user_account_id=p_user_id AND cp.deleted_at IS NULL)
$$;
CREATE OR REPLACE FUNCTION security.set_request_context(p_user_id uuid,p_tenant_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,security AS $$
BEGIN
 IF p_user_id IS NULL THEN RAISE EXCEPTION 'Authenticated user context is required'; END IF;
 IF p_tenant_id IS NOT NULL AND NOT security.is_tenant_member(p_tenant_id,p_user_id)
    AND NOT security.is_candidate_account(p_user_id)
    AND NOT EXISTS(SELECT 1 FROM security.platform_role_grant pg JOIN security.role_definition rd ON rd.id=pg.role_definition_id
                   WHERE pg.user_account_id=p_user_id AND pg.revoked_at IS NULL AND rd.role_code='platform_admin')
 THEN RAISE EXCEPTION 'User is not authorised for requested tenant context'; END IF;
 PERFORM set_config('app.user_id',p_user_id::text,true);
 PERFORM set_config('app.tenant_id',coalesce(p_tenant_id::text,''),true);
END $$;

CREATE POLICY job_public_candidate_read ON recruitment.job_requirement FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND job_status_key='job_status.published' AND security.is_candidate_account(security.current_user_id()));

DROP POLICY application_candidate_insert ON recruitment.application;
CREATE POLICY application_candidate_insert ON recruitment.application FOR INSERT
 WITH CHECK(
  tenant_id=security.current_tenant_id()
  AND application_status_key='application_status.applied'
  AND candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
  AND EXISTS(SELECT 1 FROM recruitment.job_requirement j WHERE j.id=job_requirement_id AND j.tenant_id=tenant_id
      AND j.job_status_key='job_status.published' AND (j.application_deadline IS NULL OR j.application_deadline>=now())
      AND NOT EXISTS(SELECT 1 FROM profile.blocked_party b WHERE b.candidate_profile_id=application.candidate_profile_id
                      AND b.blocked_organisation_id=j.organisation_id AND b.revoked_at IS NULL))
 );

-- A candidate's application creates one active purpose-specific access grant per tenant, not one per application.
CREATE UNIQUE INDEX uq_candidate_access_grant_active_purpose ON profile.candidate_access_grant(candidate_profile_id,tenant_id,purpose_key) WHERE revoked_at IS NULL;
CREATE OR REPLACE FUNCTION recruitment.grant_application_profile_access()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,recruitment,profile AS $$
BEGIN
 INSERT INTO profile.candidate_access_grant(candidate_profile_id,tenant_id,purpose_key,granted_by)
 VALUES(NEW.candidate_profile_id,NEW.tenant_id,'grant_purpose.job_application',NEW.created_by)
 ON CONFLICT(candidate_profile_id,tenant_id,purpose_key) WHERE revoked_at IS NULL DO NOTHING;
 RETURN NEW;
END $$;
CREATE TRIGGER trg_application_profile_access AFTER INSERT ON recruitment.application
 FOR EACH ROW EXECUTE FUNCTION recruitment.grant_application_profile_access();

-- Application state transition control and append-only history.
CREATE OR REPLACE FUNCTION recruitment.validate_application_update()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,recruitment AS $$
BEGIN
 IF NEW.row_version <> OLD.row_version + 1 THEN RAISE EXCEPTION 'Stale application version: expected row_version %',OLD.row_version+1 USING ERRCODE='40001'; END IF;
 IF NEW.application_status_key <> OLD.application_status_key AND NOT (
   (OLD.application_status_key='application_status.applied' AND NEW.application_status_key IN ('application_status.screening','application_status.shortlisted','application_status.rejected','application_status.withdrawn')) OR
   (OLD.application_status_key='application_status.screening' AND NEW.application_status_key IN ('application_status.shortlisted','application_status.interview','application_status.rejected','application_status.withdrawn')) OR
   (OLD.application_status_key='application_status.shortlisted' AND NEW.application_status_key IN ('application_status.interview','application_status.rejected','application_status.withdrawn')) OR
   (OLD.application_status_key='application_status.interview' AND NEW.application_status_key IN ('application_status.offered','application_status.rejected','application_status.withdrawn')) OR
   (OLD.application_status_key='application_status.offered' AND NEW.application_status_key IN ('application_status.joined','application_status.rejected','application_status.withdrawn'))
 ) THEN RAISE EXCEPTION 'Invalid application status transition: % -> %',OLD.application_status_key,NEW.application_status_key; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER trg_application_validate_update BEFORE UPDATE ON recruitment.application
 FOR EACH ROW EXECUTE FUNCTION recruitment.validate_application_update();
CREATE OR REPLACE FUNCTION recruitment.record_application_status_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,recruitment AS $$
BEGIN
 IF TG_OP='INSERT' THEN
  INSERT INTO recruitment.application_status_event(application_id,previous_status_key,new_status_key,changed_by,note)
  VALUES(NEW.id,NULL,NEW.application_status_key,NEW.created_by,'Application submitted');
 ELSIF NEW.application_status_key IS DISTINCT FROM OLD.application_status_key THEN
  INSERT INTO recruitment.application_status_event(application_id,previous_status_key,new_status_key,changed_by)
  VALUES(NEW.id,OLD.application_status_key,NEW.application_status_key,NEW.updated_by);
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER trg_application_status_history AFTER INSERT OR UPDATE OF application_status_key ON recruitment.application
 FOR EACH ROW EXECUTE FUNCTION recruitment.record_application_status_event();

-- A verified payment provider callback should call this once; idempotency prevents duplicate wallet credits.
CREATE OR REPLACE FUNCTION billing.credit_wallet(p_wallet_id uuid,p_amount numeric,p_idempotency_key text,p_request_hash text,p_actor_id uuid,p_reference_type text DEFAULT NULL,p_reference_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,billing,master,identity AS $$
DECLARE v_wallet billing.wallet%ROWTYPE; v_entry uuid; v_existing billing.wallet_ledger_entry%ROWTYPE;
BEGIN
 IF p_amount <= 0 THEN RAISE EXCEPTION 'Credit amount must be positive'; END IF;
 SELECT * INTO v_wallet FROM billing.wallet WHERE id=p_wallet_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Wallet not found' USING ERRCODE='P0002'; END IF;
 SELECT * INTO v_existing FROM billing.wallet_ledger_entry WHERE wallet_id=p_wallet_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN IF v_existing.request_hash<>p_request_hash THEN RAISE EXCEPTION 'Idempotency key reused with different request'; END IF; RETURN v_existing.id; END IF;
 UPDATE billing.wallet SET available_balance=available_balance+p_amount,updated_at=now() WHERE id=p_wallet_id;
 INSERT INTO billing.wallet_ledger_entry(wallet_id,entry_type_key,amount,balance_after,idempotency_key,request_hash,reference_type,reference_id,created_by)
 VALUES(p_wallet_id,'wallet_entry_type.credit',p_amount,v_wallet.available_balance+p_amount,p_idempotency_key,p_request_hash,p_reference_type,p_reference_id,p_actor_id)
 RETURNING id INTO v_entry;
 RETURN v_entry;
END $$;

-- Device/session enforcement. The API supplies a one-way device fingerprint hash, never a raw hardware identifier.
CREATE OR REPLACE FUNCTION licensing.open_user_session(
 p_user_id uuid,p_tenant_id uuid,p_device_hash char(64),p_device_type_key text,p_device_name text,p_ip inet,p_user_agent text
) RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,licensing,identity,master AS $$
DECLARE v_lic licensing.licence%ROWTYPE; v_device uuid; v_session uuid; v_active_devices integer;
BEGIN
 IF p_tenant_id IS NOT NULL THEN
  SELECT l.* INTO v_lic FROM licensing.licence l
   WHERE l.tenant_id=p_tenant_id AND l.licence_status_key='licence_status.active'
   ORDER BY l.created_at DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No active licence for tenant'; END IF;
  IF NOT EXISTS(SELECT 1 FROM licensing.seat_allocation s WHERE s.licence_id=v_lic.id AND s.user_account_id=p_user_id AND s.released_at IS NULL)
   THEN RAISE EXCEPTION 'No active seat assigned to user'; END IF;
 END IF;
 INSERT INTO licensing.registered_device(user_account_id,device_fingerprint_hash,device_type_key,device_name)
 VALUES(p_user_id,p_device_hash,p_device_type_key,p_device_name)
 ON CONFLICT(user_account_id,device_fingerprint_hash) DO UPDATE SET last_seen_at=now(),revoked_at=NULL
 RETURNING id INTO v_device;
 IF p_tenant_id IS NOT NULL THEN
  SELECT count(DISTINCT registered_device_id) INTO v_active_devices FROM licensing.user_session
   WHERE user_account_id=p_user_id AND ended_at IS NULL AND registered_device_id<>v_device;
  IF v_active_devices+1 > v_lic.maximum_devices_per_user THEN RAISE EXCEPTION 'Device limit reached'; END IF;
 END IF;
 UPDATE licensing.user_session SET ended_at=now(),end_reason_key='session_end_reason.device_replaced'
  WHERE user_account_id=p_user_id AND registered_device_id=v_device AND ended_at IS NULL;
 INSERT INTO licensing.user_session(user_account_id,registered_device_id,tenant_id,ip_address,user_agent)
 VALUES(p_user_id,v_device,p_tenant_id,p_ip,p_user_agent) RETURNING id INTO v_session;
 RETURN v_session;
END $$;

-- Sensitive actions should be recorded by the API using security.audit_event in the same business transaction.
-- Example action codes: candidate.profile.view, candidate.profile.download, application.status.change,
-- wallet.debit, role.grant, gig.assignment.accept, platform.break_glass.access.
