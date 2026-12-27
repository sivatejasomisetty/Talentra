-- V029. Disposable, seeded QA only. Exercise the runtime grants separately
-- from the fixture owner's simulation of a provider login.
BEGIN;
INSERT INTO integration.gig_provider_binding(tenant_id,worker_login,provider_code)
VALUES ('00000000-0000-4000-8000-000000000102',session_user,'qa-gig');
INSERT INTO gig.gig_request(id,tenant_id,requester_organisation_id,public_id,title,description,
    service_category_key,start_at,end_at,capacity,pricing_type_key,price_amount,currency_code)
SELECT id,'00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000202','QA-'||id,'Future work','Test','gig_service_category.design',
       now()+interval '120 days',now()+interval '121 days',1,'gig_pricing_type.fixed',100,'INR'
FROM unnest(ARRAY['00000000-0000-4000-8000-000000000761'::uuid,
                  '00000000-0000-4000-8000-000000000762'::uuid,
                  '00000000-0000-4000-8000-000000000763'::uuid,
                  '00000000-0000-4000-8000-000000000764'::uuid]) AS u(id);
INSERT INTO gig.gig_application(id,tenant_id,gig_request_id,gig_worker_profile_id) VALUES
('00000000-0000-4000-8000-000000000771','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000761','00000000-0000-4000-8000-000000000701'),
('00000000-0000-4000-8000-000000000772','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000762','00000000-0000-4000-8000-000000000701'),
('00000000-0000-4000-8000-000000000773','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000763','00000000-0000-4000-8000-000000000701'),
('00000000-0000-4000-8000-000000000774','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000764','00000000-0000-4000-8000-000000000701');

SET LOCAL ROLE talentra_app;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000008','00000000-0000-4000-8000-000000000101');
DO $$ BEGIN
    IF gig.decide_application('00000000-0000-4000-8000-000000000771','withdraw',NULL) IS NOT NULL
       OR EXISTS(SELECT FROM gig.worker_shift('00000000-0000-4000-8000-000000000771'))
    THEN RAISE EXCEPTION 'Cross-workspace decision or disclosure'; END IF;
    IF has_function_privilege(current_user,'integration.claim_gig_command(uuid)','EXECUTE')
       OR has_function_privilege(current_user,
          'integration.reconcile_gig_snapshot(uuid,uuid,text,text,timestamptz,text,text,numeric,numeric,numeric)','EXECUTE')
       OR has_table_privilege(current_user,'gig.external_fulfilment_reference','UPDATE')
    THEN RAISE EXCEPTION 'Provider privileges exposed'; END IF;
END $$;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000008','00000000-0000-4000-8000-000000000102');
DO $$ BEGIN
    IF gig.decide_application('00000000-0000-4000-8000-000000000771','reject','00000000-0000-4000-8000-000000000761') IS NOT NULL
       OR gig.decide_application('00000000-0000-4000-8000-000000000771','withdraw',NULL) IS DISTINCT FROM 'withdrawn'
    THEN RAISE EXCEPTION 'Withdrawal failed'; END IF;
END $$;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000102');
DO $$ BEGIN
    IF gig.decide_application('00000000-0000-4000-8000-000000000772','withdraw',NULL) IS NOT NULL
       OR gig.decide_application('00000000-0000-4000-8000-000000000772','reject','00000000-0000-4000-8000-000000000761') IS NOT NULL
       OR gig.decide_application('00000000-0000-4000-8000-000000000771','reject','00000000-0000-4000-8000-000000000761') IS NOT NULL
    THEN RAISE EXCEPTION 'Invalid employer action'; END IF;
    IF gig.decide_application('00000000-0000-4000-8000-000000000772','reject','00000000-0000-4000-8000-000000000762') IS DISTINCT FROM 'rejected'
    THEN RAISE EXCEPTION 'Rejection failed'; END IF;
    PERFORM gig.accept_gig_application('00000000-0000-4000-8000-000000000773',security.current_user_id());
END $$;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000008','00000000-0000-4000-8000-000000000102');
DO $$ BEGIN
    IF gig.decide_application('00000000-0000-4000-8000-000000000773','withdraw',NULL) IS NOT NULL THEN
        RAISE EXCEPTION 'Stale withdrawal cancelled a reservation';
    END IF;
    FOR i IN 1..2 LOOP
        IF gig.decide_application('00000000-0000-4000-8000-000000000773','cancel',NULL) IS DISTINCT FROM 'cancelled'
        THEN RAISE EXCEPTION 'Local cancellation retry failed'; END IF;
    END LOOP;
END $$;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000102');
-- Same worker and time window. The local cancellation must free the window.
SELECT gig.accept_gig_application('00000000-0000-4000-8000-000000000774',security.current_user_id());
RESET ROLE;
DO $$
DECLARE
    t uuid := '00000000-0000-4000-8000-000000000102';
    a uuid;
    stamp timestamptz := clock_timestamp();
    cmd record;
BEGIN
    IF NOT EXISTS (SELECT FROM gig.gig_request WHERE id='00000000-0000-4000-8000-000000000763'
        AND accepted_count=0 AND request_status_key='gig_request_status.open')
    THEN RAISE EXCEPTION 'Local reservation was retained'; END IF;
    SELECT id INTO STRICT a FROM gig.gig_assignment WHERE gig_application_id='00000000-0000-4000-8000-000000000774';
    IF integration.reconcile_gig_snapshot(t,a,'e','ref',stamp,'assigned','INR',100,0,NULL) IS NOT NULL
    THEN RAISE EXCEPTION 'Unsent handoff accepted'; END IF;
    SELECT * INTO STRICT cmd FROM integration.claim_gig_command(t);
    IF cmd.kind<>'gig.handoff' OR cmd.command_key<>'gig:handoff:'||a
       OR EXISTS (SELECT FROM integration.claim_gig_command(t))
    THEN RAISE EXCEPTION 'Suppression or lease failed'; END IF;
    stamp := clock_timestamp();
    IF integration.reconcile_gig_snapshot(t,a,'e','ref',stamp,'assigned','INR',100,0,NULL)
        IS DISTINCT FROM 'applied' THEN RAISE EXCEPTION 'Snapshot failed'; END IF;
    IF integration.reconcile_gig_snapshot(t,a,'e','ref',stamp,'assigned','INR',100,0,NULL)
        IS DISTINCT FROM 'duplicate' THEN RAISE EXCEPTION 'Duplicate failed'; END IF;
    IF integration.reconcile_gig_snapshot(t,a,'old','ref',stamp-interval '1 microsecond','assigned','INR',1,0,NULL)
        IS DISTINCT FROM 'stale' THEN RAISE EXCEPTION 'Stale event failed'; END IF;
    stamp := clock_timestamp();
    IF integration.reconcile_gig_snapshot(t,a,'e','ref',stamp,'assigned','INR',200,0,NULL) IS NOT NULL
       OR integration.reconcile_gig_snapshot(t,a,'bad','ref',stamp,'assigned','USD',100,0,NULL) IS NOT NULL
       OR integration.reconcile_gig_snapshot(t,a,'bad','ref',stamp,'assigned','INR',-1,0,NULL) IS NOT NULL
       OR integration.reconcile_gig_snapshot(t,a,'bad','ref',stamp,'assigned','INR',1.234,0,NULL) IS NOT NULL
       OR integration.reconcile_gig_snapshot(t,a,'bad','ref',stamp,'completed','INR',100,0,NULL) IS NOT NULL
       OR integration.reconcile_gig_snapshot(t,a,'bad','other',stamp,'assigned','INR',100,0,NULL) IS NOT NULL
       OR integration.reconcile_gig_snapshot('00000000-0000-4000-8000-000000000101',a,'bad','ref',stamp,'assigned','INR',100,0,NULL) IS NOT NULL
    THEN RAISE EXCEPTION 'Invalid snapshot accepted'; END IF;
END $$;
SET LOCAL ROLE talentra_app;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000008','00000000-0000-4000-8000-000000000102');
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM gig.external_fulfilment_reference WHERE provider_code='qa-gig'
                  AND total_earnings=0 AND estimated_earnings=100 AND projected_earnings IS NULL)
    THEN RAISE EXCEPTION 'Worker earnings changed or hidden'; END IF;
    FOR i IN 1..2 LOOP
        IF gig.decide_application('00000000-0000-4000-8000-000000000774','cancel',NULL) IS DISTINCT FROM 'cancellation_pending'
        THEN RAISE EXCEPTION 'Dispatched cancellation must wait'; END IF;
    END LOOP;
    IF NOT EXISTS(SELECT FROM gig.worker_shift('00000000-0000-4000-8000-000000000774') WHERE worker_action='cancellation_pending')
    THEN RAISE EXCEPTION 'Missing pending worker status'; END IF;
END $$;
RESET ROLE;
DO $$
DECLARE
    t uuid := '00000000-0000-4000-8000-000000000102';
    a uuid;
    cmd record;
BEGIN
    SELECT id INTO STRICT a FROM gig.gig_assignment WHERE gig_application_id='00000000-0000-4000-8000-000000000774';
    IF NOT EXISTS (SELECT FROM gig.gig_request WHERE id='00000000-0000-4000-8000-000000000764' AND accepted_count=1)
    THEN RAISE EXCEPTION 'Premature release'; END IF;
    SELECT * INTO STRICT cmd FROM integration.claim_gig_command(t);
    IF cmd.kind<>'gig.cancel' OR cmd.body->>'external_reference' IS DISTINCT FROM 'ref'
    THEN RAISE EXCEPTION 'Cancellation missing provider reference'; END IF;
    IF integration.reconcile_gig_snapshot(t,a,'cancel','ref',clock_timestamp(),'cancelled','INR',NULL,0,NULL)
        IS DISTINCT FROM 'applied' THEN RAISE EXCEPTION 'Provider cancellation failed'; END IF;
    IF NOT EXISTS (SELECT FROM gig.gig_request WHERE id='00000000-0000-4000-8000-000000000764' AND accepted_count=0
                   AND request_status_key='gig_request_status.open')
       OR EXISTS(SELECT FROM integration.claim_gig_command(t))
    THEN RAISE EXCEPTION 'Confirmed cancellation failed to release slot or close command'; END IF;
END $$;
ROLLBACK;
