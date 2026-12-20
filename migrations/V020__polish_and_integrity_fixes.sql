-- V020: Final polish and integrity fixes before schema freeze.
-- Covers: shared set_updated_at() trigger, gig_request 'filled' status sync,
-- invoice total math CHECK, and duplicate RLS policy cleanup.

-- 1) Shared BEFORE UPDATE trigger to keep updated_at fresh on direct SQL updates.
CREATE OR REPLACE FUNCTION security.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

DO $$
DECLARE
    rec record;
BEGIN
    FOR rec IN
        SELECT c.table_schema, c.table_name
        FROM information_schema.columns c
        JOIN information_schema.tables t
          ON t.table_schema = c.table_schema
         AND t.table_name   = c.table_name
        WHERE c.column_name = 'updated_at'
          AND t.table_type  = 'BASE TABLE'
          AND c.table_schema IN (
              'identity', 'tenant', 'organisation', 'profile',
              'recruitment', 'sourcing', 'gig', 'billing',
              'integration', 'support'
          )
    LOOP
        EXECUTE format(
            'DROP TRIGGER IF EXISTS trg_%I_set_updated_at ON %I.%I;',
            rec.table_name, rec.table_schema, rec.table_name
        );
        EXECUTE format(
            'CREATE TRIGGER trg_%I_set_updated_at BEFORE UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION security.set_updated_at();',
            rec.table_name, rec.table_schema, rec.table_name
        );
    END LOOP;
END;
$$;

-- 2) Sync gig_request.request_status_key to 'gig_request_status.filled' when capacity is reached.
CREATE OR REPLACE FUNCTION gig.accept_gig_application(p_application_id uuid, p_reviewer_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, gig, security, master
AS $$
DECLARE
    v_app gig.gig_application%ROWTYPE;
    v_request gig.gig_request%ROWTYPE;
    v_assignment_id uuid;
BEGIN
    IF p_reviewer_id IS DISTINCT FROM security.current_user_id() THEN
        RAISE EXCEPTION 'Reviewer context does not match authenticated actor';
    END IF;

    SELECT * INTO v_app
    FROM gig.gig_application
    WHERE id = p_application_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Gig application not found' USING ERRCODE = 'P0002';
    END IF;

    IF v_app.tenant_id IS DISTINCT FROM security.current_tenant_id()
       OR NOT (security.has_tenant_role(v_app.tenant_id, 'tenant_admin')
               OR security.has_tenant_role(v_app.tenant_id, 'employer_admin')) THEN
        RAISE EXCEPTION 'Gig acceptance permission denied';
    END IF;

    SELECT * INTO v_request
    FROM gig.gig_request
    WHERE id = v_app.gig_request_id AND tenant_id = v_app.tenant_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Gig request not found in application tenant';
    END IF;
    IF v_app.application_status_key <> 'gig_application_status.applied' THEN
        RAISE EXCEPTION 'Gig application is not pending';
    END IF;
    IF v_request.request_status_key <> 'gig_request_status.open'
       OR v_request.accepted_count >= v_request.capacity THEN
        RAISE EXCEPTION 'Gig request is not available';
    END IF;

    UPDATE gig.gig_request
       SET accepted_count = accepted_count + 1,
           request_status_key = CASE
               WHEN accepted_count + 1 >= capacity THEN 'gig_request_status.filled'
               ELSE request_status_key
           END,
           updated_at = now()
     WHERE id = v_request.id;

    INSERT INTO gig.gig_assignment(
        tenant_id, gig_application_id, gig_worker_profile_id, gig_request_id, start_at, end_at
    ) VALUES (
        v_app.tenant_id, v_app.id, v_app.gig_worker_profile_id, v_request.id, v_request.start_at, v_request.end_at
    ) RETURNING id INTO v_assignment_id;

    UPDATE gig.gig_application
       SET application_status_key = 'gig_application_status.accepted',
           reviewed_at = now(),
           reviewed_by = p_reviewer_id
     WHERE id = v_app.id;

    INSERT INTO security.audit_event(
        actor_user_id, tenant_id, action_code, resource_type, resource_id, metadata
    ) VALUES (
        p_reviewer_id, v_app.tenant_id, 'gig.application.accepted', 'gig_application', v_app.id,
        jsonb_build_object('gig_request_id', v_request.id, 'gig_assignment_id', v_assignment_id)
    );

    RETURN v_assignment_id;
END;
$$;
REVOKE ALL ON FUNCTION gig.accept_gig_application(uuid, uuid) FROM PUBLIC;

-- 3) Enforce invoice arithmetic integrity.
ALTER TABLE billing.invoice
    ADD CONSTRAINT ck_invoice_total_matches
    CHECK (total_amount = subtotal + tax_amount);

-- 4) Remove redundant duplicate SELECT policy on gig.gig_request (identical to gig_request_open_worker_read).
DROP POLICY IF EXISTS gig_request_platform_discovery_read ON gig.gig_request;