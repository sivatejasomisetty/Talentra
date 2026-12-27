-- Accepted work is handed off through an outbox. No network activity occurs
-- in the acceptance transaction. Only a separately provisioned provider
-- worker may claim commands and reconcile verified full snapshots.
CREATE TABLE integration.gig_provider_binding (
    tenant_id uuid PRIMARY KEY REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    worker_login name NOT NULL CHECK (worker_login NOT IN ('talentra_app','')),
    provider_code varchar(80) NOT NULL CHECK (btrim(provider_code) <> '')
);
ALTER TABLE integration.gig_provider_binding ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON integration.gig_provider_binding FROM PUBLIC;

ALTER TABLE gig.gig_assignment ADD COLUMN cancellation_requested_at timestamptz;
ALTER TABLE gig.external_fulfilment_reference ADD COLUMN provider_observed_at timestamptz;
CREATE INDEX idx_gig_outbox_delivery ON integration.outbox_event
    ((payload->>'tenant_id'),available_at,id)
    WHERE aggregate_type='gig_assignment' AND outbox_status_key IN
      ('outbox_status.pending','outbox_status.retry','outbox_status.processing');

CREATE FUNCTION gig.enqueue_assignment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
BEGIN
    IF NEW.assignment_status_key<>'gig_assignment_status.assigned' THEN RETURN NEW; END IF;
    -- Recheck eligibility after any wait for the application and request locks.
    IF NEW.start_at<=clock_timestamp() OR NOT EXISTS (
        SELECT FROM gig.gig_request r
        JOIN gig.gig_worker_profile w ON w.id=NEW.gig_worker_profile_id
        WHERE (r.id,r.tenant_id)=(NEW.gig_request_id,NEW.tenant_id)
          AND w.worker_status_key='gig_worker_status.active'
          AND w.user_account_id IS DISTINCT FROM security.current_user_id()
          AND r.created_by IS DISTINCT FROM w.user_account_id
          AND NOT EXISTS (SELECT FROM gig.worker_list_entry l WHERE l.tenant_id=r.tenant_id
              AND l.organisation_id=r.requester_organisation_id AND l.gig_worker_profile_id=w.id
              AND l.list_type_key='gig_worker_list_type.blacklist')
    ) THEN
        RAISE EXCEPTION 'Shift or worker unavailable';
    END IF;
    IF EXISTS (
        SELECT FROM gig.gig_request r WHERE r.id=NEW.gig_request_id AND r.tenant_id=NEW.tenant_id
          AND r.external_fulfilment_required
    ) THEN
        INSERT INTO integration.outbox_event(aggregate_type,aggregate_id,event_type,idempotency_key,payload)
        VALUES ('gig_assignment',NEW.id::text,'gig.handoff','gig:handoff:'||NEW.id,
                jsonb_build_object('assignment_id',NEW.id,'tenant_id',NEW.tenant_id,
                    'worker_id',NEW.gig_worker_profile_id,'request_id',NEW.gig_request_id,
                    'start_at',NEW.start_at,'end_at',NEW.end_at));
    END IF;
    RETURN NEW;
END
$$;
REVOKE ALL ON FUNCTION gig.enqueue_assignment() FROM PUBLIC;
CREATE TRIGGER trg_gig_handoff AFTER INSERT ON gig.gig_assignment
    FOR EACH ROW EXECUTE FUNCTION gig.enqueue_assignment();

-- Match V020's application -> request lock order. A stale withdrawal must
-- never cancel an assignment accepted while the worker was viewing the page.
CREATE FUNCTION gig.decide_application(p_application uuid,p_action text,p_request uuid)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
    actor uuid := security.current_user_id();
    workspace uuid := security.current_tenant_id();
    a gig.gig_application%ROWTYPE;
    r gig.gig_request%ROWTYPE;
    g gig.gig_assignment%ROWTYPE;
    handoff integration.outbox_event%ROWTYPE;
    target text;
    result text;
    linked boolean;
BEGIN
    IF actor IS NULL OR workspace IS NULL OR p_action IS NULL
       OR p_action NOT IN ('reject','withdraw','cancel') THEN RETURN NULL; END IF;
    SELECT app.* INTO a FROM gig.gig_application app
    JOIN gig.gig_worker_profile w ON w.id=app.gig_worker_profile_id
    WHERE app.id=p_application AND app.tenant_id=workspace AND (
       (p_action='reject' AND app.gig_request_id=p_request AND actor<>w.user_account_id
        AND security.is_tenant_member(workspace) AND
          (security.has_tenant_role(workspace,'tenant_admin') OR security.has_tenant_role(workspace,'employer_admin')))
       OR (p_action IN ('withdraw','cancel') AND p_request IS NULL
           AND w.user_account_id=actor AND w.worker_status_key='gig_worker_status.active'))
    FOR UPDATE OF app;
    IF NOT FOUND THEN RETURN NULL; END IF;
    SELECT * INTO STRICT r FROM gig.gig_request WHERE id=a.gig_request_id AND tenant_id=workspace FOR UPDATE;
    IF p_action IN ('reject','withdraw') THEN
        result := CASE WHEN p_action='reject' THEN 'rejected' ELSE 'withdrawn' END;
        target := 'gig_application_status.'||result;
        IF a.application_status_key=target THEN RETURN result; END IF;
        IF a.application_status_key<>'gig_application_status.applied' OR r.start_at<=clock_timestamp()
           OR r.request_status_key NOT IN ('gig_request_status.open','gig_request_status.filled')
        THEN RETURN NULL; END IF;
        UPDATE gig.gig_application SET application_status_key=target,
            reviewed_at=CASE WHEN p_action='reject' THEN clock_timestamp() END,
            reviewed_by=CASE WHEN p_action='reject' THEN actor END
        WHERE id=a.id;
    ELSE
        IF a.application_status_key<>'gig_application_status.accepted' THEN RETURN NULL; END IF;
        SELECT * INTO g FROM gig.gig_assignment
        WHERE gig_application_id=a.id AND gig_worker_profile_id=a.gig_worker_profile_id
          AND gig_request_id=r.id AND tenant_id=workspace FOR UPDATE;
        IF NOT FOUND THEN RETURN NULL; END IF;
        IF g.assignment_status_key='gig_assignment_status.cancelled' THEN RETURN 'cancelled'; END IF;
        IF g.cancellation_requested_at IS NOT NULL THEN RETURN 'cancellation_pending'; END IF;
        IF g.assignment_status_key<>'gig_assignment_status.assigned' OR r.accepted_count<1
           OR r.request_status_key NOT IN ('gig_request_status.open','gig_request_status.filled')
        THEN RETURN NULL; END IF;
        SELECT * INTO handoff FROM integration.outbox_event
        WHERE idempotency_key='gig:handoff:'||g.id FOR UPDATE;
        SELECT EXISTS(SELECT FROM gig.external_fulfilment_reference WHERE gig_assignment_id=g.id) INTO linked;
        IF least(g.start_at,r.start_at)<=clock_timestamp() THEN RETURN NULL; END IF;
        IF NOT linked AND (NOT r.external_fulfilment_required OR
           (handoff.outbox_status_key='outbox_status.pending' AND handoff.attempt_count=0)) THEN
            UPDATE integration.outbox_event SET outbox_status_key='outbox_status.processed',
                processed_at=clock_timestamp(),payload=payload||'{"suppressed":true}'::jsonb
            WHERE id=handoff.id;
            -- V024 releases capacity and reopens a filled request exactly once.
            UPDATE gig.gig_assignment SET assignment_status_key='gig_assignment_status.cancelled'
            WHERE id=g.id;
            result := 'cancelled';
        ELSE
            -- A missing legacy handoff with no reference has unknown ownership.
            IF NOT linked AND handoff.id IS NULL THEN RETURN NULL; END IF;
            INSERT INTO integration.outbox_event(aggregate_type,aggregate_id,event_type,idempotency_key,payload)
            VALUES ('gig_assignment',g.id::text,'gig.cancel','gig:cancel:'||g.id,
                    jsonb_build_object('tenant_id',workspace,'assignment_id',g.id))
            ON CONFLICT (idempotency_key) DO NOTHING;
            IF NOT FOUND THEN RETURN NULL; END IF;
            UPDATE gig.gig_assignment SET cancellation_requested_at=clock_timestamp() WHERE id=g.id;
            result := 'cancellation_pending';
        END IF;
    END IF;
    INSERT INTO security.audit_event(actor_user_id,tenant_id,action_code,resource_type,resource_id,metadata)
    VALUES (actor,workspace,'gig.application.'||result,'gig_application',a.id,
            jsonb_build_object('gig_request_id',r.id,'gig_assignment_id',g.id));
    RETURN result;
END
$$;
REVOKE ALL ON FUNCTION gig.decide_application(uuid,text,uuid) FROM PUBLIC;

-- Retain the worker's shift details when the last place fills and the
-- public discovery policy stops returning the request.
CREATE FUNCTION gig.worker_shift(p_application uuid)
RETURNS TABLE(title varchar,start_at timestamptz,end_at timestamptz,worker_action text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
    SELECT r.title,coalesce(g.start_at,r.start_at),coalesce(g.end_at,r.end_at),
        CASE
          WHEN g.cancellation_requested_at IS NOT NULL THEN 'cancellation_pending'
          WHEN least(r.start_at,g.start_at)<=now()
               OR r.request_status_key NOT IN ('gig_request_status.open','gig_request_status.filled') THEN NULL
          WHEN a.application_status_key='gig_application_status.applied' THEN 'withdraw'
          WHEN g.assignment_status_key='gig_assignment_status.assigned'
               AND NOT EXISTS (SELECT FROM integration.outbox_event WHERE idempotency_key='gig:cancel:'||g.id)
               AND (NOT r.external_fulfilment_required
                 OR EXISTS (SELECT FROM integration.outbox_event WHERE idempotency_key='gig:handoff:'||g.id)
                 OR EXISTS (SELECT FROM gig.external_fulfilment_reference WHERE gig_assignment_id=g.id))
          THEN 'cancel'
        END
    FROM gig.gig_application a
    JOIN gig.gig_worker_profile w ON w.id=a.gig_worker_profile_id
    JOIN gig.gig_request r ON (r.id,r.tenant_id)=(a.gig_request_id,a.tenant_id)
    LEFT JOIN gig.gig_assignment g ON (g.gig_application_id,g.tenant_id,g.gig_worker_profile_id)=(a.id,a.tenant_id,w.id)
    WHERE a.id=p_application AND w.user_account_id=security.current_user_id()
      AND a.tenant_id=security.current_tenant_id() AND w.worker_status_key='gig_worker_status.active'
$$;
REVOKE ALL ON FUNCTION gig.worker_shift(uuid) FROM PUBLIC;
DO $$ BEGIN
    IF EXISTS (SELECT FROM pg_roles WHERE rolname='talentra_app') THEN
        REVOKE INSERT,UPDATE,DELETE ON gig.external_fulfilment_reference FROM talentra_app;
        GRANT EXECUTE ON FUNCTION gig.decide_application(uuid,text,uuid),gig.worker_shift(uuid) TO talentra_app;
    END IF;
END $$;

-- An expired delivery lease can be reclaimed with the same idempotency key.
-- Do not send a cancellation before the provider has returned its reference.
CREATE FUNCTION integration.claim_gig_command(p_tenant uuid)
RETURNS TABLE(command_key text,kind text,body jsonb)
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $$
    WITH next_command AS (
        SELECT e.id,f.external_reference
        FROM integration.gig_provider_binding b
        JOIN gig.gig_assignment g ON g.tenant_id=b.tenant_id
        JOIN integration.outbox_event e ON e.aggregate_id=g.id::text AND e.aggregate_type='gig_assignment'
        LEFT JOIN gig.external_fulfilment_reference f ON f.gig_assignment_id=g.id
        WHERE b.tenant_id=p_tenant AND b.worker_login=session_user
          AND e.event_type IN ('gig.handoff','gig.cancel')
          AND e.outbox_status_key IN ('outbox_status.pending','outbox_status.retry','outbox_status.processing')
          AND e.payload->>'tenant_id'=p_tenant::text
          AND ((e.outbox_status_key IN ('outbox_status.pending','outbox_status.retry') AND e.available_at<=now())
            OR (e.outbox_status_key='outbox_status.processing' AND e.locked_at<=now()-interval '5 minutes'))
          AND ((e.event_type='gig.handoff' AND f.id IS NULL AND g.assignment_status_key='gig_assignment_status.assigned')
            OR (e.event_type='gig.cancel' AND f.provider_code=b.provider_code
                AND g.cancellation_requested_at IS NOT NULL))
        ORDER BY e.available_at,e.id LIMIT 1 FOR UPDATE OF e SKIP LOCKED
    )
    UPDATE integration.outbox_event o SET outbox_status_key='outbox_status.processing',
        locked_at=clock_timestamp(),attempt_count=attempt_count+1
    FROM next_command n WHERE o.id=n.id
    RETURNING o.idempotency_key::text,o.event_type::text,
              o.payload||jsonb_strip_nulls(jsonb_build_object('external_reference',n.external_reference))
$$;

-- Only an authenticated provider adapter may submit a complete snapshot.
-- Provider identity comes from the database login, never the event body.
CREATE FUNCTION integration.reconcile_gig_snapshot(
    p_tenant uuid,p_assignment uuid,p_event text,p_reference text,p_observed timestamptz,
    p_status text,p_currency text,p_estimated numeric,p_total numeric,p_projected numeric
) RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET timezone='UTC' AS $$
DECLARE
    provider text;
    snapshot jsonb;
    digest text;
    prev integration.inbox_event%ROWTYPE;
    g gig.gig_assignment%ROWTYPE;
    f gig.external_fulfilment_reference%ROWTYPE;
    r gig.gig_request%ROWTYPE;
    next_status text;
    outcome text := 'applied';
BEGIN
    SELECT provider_code INTO provider FROM integration.gig_provider_binding
    WHERE tenant_id=p_tenant AND worker_login=session_user;
    IF NOT FOUND OR p_event IS NULL OR length(btrim(p_event)) NOT BETWEEN 1 AND 180 OR length(p_event)>180
       OR p_reference IS NULL OR length(btrim(p_reference)) NOT BETWEEN 1 AND 180 OR length(p_reference)>180
       OR p_observed IS NULL OR NOT isfinite(p_observed) OR p_observed>clock_timestamp()
       OR p_status IS NULL OR p_status NOT IN ('assigned','in_progress','completed','cancelled','cancellation_declined')
       OR p_currency IS NULL OR EXISTS (
           SELECT FROM unnest(ARRAY[p_estimated,p_total,p_projected]) n
           WHERE n<0 OR n>=1000000000000 OR n<>round(n,2))
    THEN RETURN NULL; END IF;
    SELECT req.* INTO r FROM gig.gig_request req
    JOIN gig.gig_assignment ga ON ga.gig_request_id=req.id AND ga.tenant_id=req.tenant_id
    WHERE ga.id=p_assignment AND req.tenant_id=p_tenant FOR UPDATE OF req;
    IF NOT FOUND OR r.currency_code::text<>p_currency OR NOT r.external_fulfilment_required THEN
        RETURN NULL;
    END IF;
    SELECT * INTO STRICT g FROM gig.gig_assignment WHERE id=p_assignment AND tenant_id=p_tenant FOR UPDATE;
    SELECT * INTO f FROM gig.external_fulfilment_reference WHERE gig_assignment_id=g.id FOR UPDATE;
    IF f.id IS NOT NULL AND (f.provider_code<>provider OR f.external_reference<>p_reference)
    THEN RETURN NULL; END IF;
    IF f.id IS NULL AND NOT EXISTS (
        SELECT FROM integration.outbox_event WHERE idempotency_key='gig:handoff:'||g.id AND attempt_count>0
    ) THEN RETURN NULL; END IF;
    snapshot := jsonb_build_object('assignment_id',g.id,'tenant_id',p_tenant,'reference',p_reference,
        'observed',p_observed,'status',p_status,'currency',p_currency,
        'estimated',round(p_estimated,2),'total',round(p_total,2),'projected',round(p_projected,2));
    digest := encode(sha256(convert_to(snapshot::text,'UTF8')),'hex');
    SELECT * INTO prev FROM integration.inbox_event WHERE provider_code=provider AND provider_event_id=p_event;
    IF FOUND THEN
        IF prev.event_type='gig.snapshot' AND prev.payload=snapshot THEN RETURN 'duplicate'; END IF;
        RETURN NULL;
    END IF;
    next_status := 'gig_assignment_status.'||p_status;
    IF f.provider_observed_at IS NOT NULL AND p_observed<f.provider_observed_at THEN
        outcome := 'stale';
    ELSIF p_observed=f.provider_observed_at OR p_observed<g.created_at THEN
        RETURN NULL;
    ELSIF p_status='cancellation_declined' THEN
        IF g.cancellation_requested_at IS NULL OR p_observed<g.cancellation_requested_at
           OR NOT EXISTS (SELECT FROM integration.outbox_event WHERE idempotency_key='gig:cancel:'||g.id AND attempt_count>0)
        THEN RETURN NULL; END IF;
        next_status := g.assignment_status_key;
    ELSIF (g.assignment_status_key IN ('gig_assignment_status.cancelled','gig_assignment_status.completed')
           AND g.assignment_status_key<>next_status)
       OR (g.assignment_status_key='gig_assignment_status.in_progress' AND p_status='assigned')
       OR (p_status IN ('in_progress','completed') AND p_observed<g.start_at)
    THEN RETURN NULL; END IF;

    INSERT INTO integration.inbox_event(provider_code,provider_event_id,event_type,payload_hash,payload,
                                         inbox_status_key,processed_at)
    VALUES(provider,p_event,'gig.snapshot',digest,snapshot,'inbox_status.processed',clock_timestamp())
    ON CONFLICT(provider_code,provider_event_id) DO NOTHING;
    IF NOT FOUND THEN RETURN NULL; END IF;
    IF outcome='stale' THEN RETURN outcome; END IF;

    INSERT INTO gig.external_fulfilment_reference(gig_assignment_id,provider_code,external_reference,
        external_status,estimated_earnings,total_earnings,projected_earnings,currency_code,
        last_reconciled_at,raw_payload_hash,provider_observed_at)
    VALUES(g.id,provider,p_reference,p_status,p_estimated,p_total,p_projected,p_currency,
           clock_timestamp(),digest,p_observed)
    ON CONFLICT (gig_assignment_id) DO UPDATE SET external_status=EXCLUDED.external_status,
        estimated_earnings=EXCLUDED.estimated_earnings,total_earnings=EXCLUDED.total_earnings,
        projected_earnings=EXCLUDED.projected_earnings,currency_code=EXCLUDED.currency_code,
        last_reconciled_at=EXCLUDED.last_reconciled_at,raw_payload_hash=EXCLUDED.raw_payload_hash,
        provider_observed_at=EXCLUDED.provider_observed_at;
    UPDATE gig.gig_assignment SET assignment_status_key=next_status,
        cancellation_requested_at=CASE WHEN p_status='assigned' THEN cancellation_requested_at END
    WHERE id=g.id;
    UPDATE integration.outbox_event SET outbox_status_key='outbox_status.processed',
        processed_at=clock_timestamp(),locked_at=NULL
    WHERE idempotency_key IN ('gig:handoff:'||g.id,
            CASE WHEN p_status<>'assigned' THEN 'gig:cancel:'||g.id END)
      AND outbox_status_key<>'outbox_status.processed';
    RETURN outcome;
END
$$;
REVOKE ALL ON FUNCTION integration.claim_gig_command(uuid),
    integration.reconcile_gig_snapshot(uuid,uuid,text,text,timestamptz,text,text,numeric,numeric,numeric) FROM PUBLIC;
