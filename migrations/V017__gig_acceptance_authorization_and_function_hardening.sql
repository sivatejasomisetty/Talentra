-- Harden the gig acceptance path. Capacity, reviewer authority and assignment insertion are one atomic operation.
CREATE OR REPLACE FUNCTION gig.accept_gig_application(p_application_id uuid, p_reviewer_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,gig,security,master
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
    WHERE id=p_application_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Gig application not found' USING ERRCODE='P0002';
    END IF;

    IF v_app.tenant_id IS DISTINCT FROM security.current_tenant_id()
       OR NOT (security.has_tenant_role(v_app.tenant_id,'tenant_admin')
               OR security.has_tenant_role(v_app.tenant_id,'employer_admin')) THEN
        RAISE EXCEPTION 'Gig acceptance permission denied';
    END IF;

    SELECT * INTO v_request
    FROM gig.gig_request
    WHERE id=v_app.gig_request_id AND tenant_id=v_app.tenant_id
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

    -- The request row lock serializes capacity checks. The exclusion constraint serializes overlapping worker windows.
    UPDATE gig.gig_request
       SET accepted_count=accepted_count+1, updated_at=now()
     WHERE id=v_request.id;

    INSERT INTO gig.gig_assignment(
        tenant_id,gig_application_id,gig_worker_profile_id,gig_request_id,start_at,end_at
    ) VALUES (
        v_app.tenant_id,v_app.id,v_app.gig_worker_profile_id,v_request.id,v_request.start_at,v_request.end_at
    ) RETURNING id INTO v_assignment_id;

    UPDATE gig.gig_application
       SET application_status_key='gig_application_status.accepted',
           reviewed_at=now(),reviewed_by=p_reviewer_id
     WHERE id=v_app.id;

    INSERT INTO security.audit_event(
        actor_user_id,tenant_id,action_code,resource_type,resource_id,metadata
    ) VALUES (
        p_reviewer_id,v_app.tenant_id,'gig.application.accepted','gig_application',v_app.id,
        jsonb_build_object('gig_request_id',v_request.id,'gig_assignment_id',v_assignment_id)
    );

    RETURN v_assignment_id;
END;
$$;
REVOKE ALL ON FUNCTION gig.accept_gig_application(uuid,uuid) FROM PUBLIC;
