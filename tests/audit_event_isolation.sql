-- Repeatable tenant-isolation and immutability test for security.audit_event.
-- Requires demo_seed.sql, V019, and create_app_role.sql.
-- Executes under talentra_app and rolls back all test data.
BEGIN;
INSERT INTO security.audit_event(actor_user_id, tenant_id, action_code, resource_type)
VALUES (
 '00000000-0000-4000-8000-000000000002',
 '00000000-0000-4000-8000-000000000101',
 'test.audit.isolation_fixture',
 'tenant'
);
SET LOCAL ROLE talentra_app;

-- 1) Tenant B (DEMO-EMP) admin sees Tenant B events, zero Tenant A (DEMO-UNI) events.
SELECT security.set_request_context('00000000-0000-4000-8000-000000000004', '00000000-0000-4000-8000-000000000102');
DO $$
DECLARE v_own int; v_other int;
BEGIN
 SELECT count(*) INTO v_own FROM security.audit_event WHERE tenant_id = '00000000-0000-4000-8000-000000000102';
 SELECT count(*) INTO v_other FROM security.audit_event WHERE tenant_id = '00000000-0000-4000-8000-000000000101';
 IF v_own < 1 OR v_other <> 0 THEN
  RAISE EXCEPTION 'Tenant B audit isolation failed: own=%, other=%', v_own, v_other;
 END IF;
END $$;

-- 2) Tenant A (DEMO-UNI) admin sees Tenant A events, zero Tenant B events.
SELECT security.set_request_context('00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000101');
DO $$
DECLARE v_own int; v_other int;
BEGIN
 SELECT count(*) INTO v_own FROM security.audit_event WHERE tenant_id = '00000000-0000-4000-8000-000000000101';
 SELECT count(*) INTO v_other FROM security.audit_event WHERE tenant_id = '00000000-0000-4000-8000-000000000102';
 IF v_own < 1 OR v_other <> 0 THEN
  RAISE EXCEPTION 'Tenant A audit isolation failed: own=%, other=%', v_own, v_other;
 END IF;
END $$;

-- 3) Tenant A cannot insert an event claiming Tenant B, nor forge another actor_user_id.
DO $$
BEGIN
 BEGIN
  INSERT INTO security.audit_event(actor_user_id, tenant_id, action_code, resource_type)
  VALUES ('00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000102', 'forged.tenant', 'tenant');
  RAISE EXCEPTION 'Cross-tenant audit insert should have failed';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  INSERT INTO security.audit_event(actor_user_id, tenant_id, action_code, resource_type)
  VALUES ('00000000-0000-4000-8000-000000000004', '00000000-0000-4000-8000-000000000101', 'forged.actor', 'tenant');
  RAISE EXCEPTION 'Forged actor audit insert should have failed';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END $$;

-- 4) Ordinary application role cannot UPDATE or DELETE audit events.
DO $$
BEGIN
 BEGIN
  UPDATE security.audit_event SET action_code = 'tampered';
  RAISE EXCEPTION 'Audit UPDATE should have failed';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  DELETE FROM security.audit_event;
  RAISE EXCEPTION 'Audit DELETE should have failed';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END $$;

-- 4b) Error details are write-only for the API role; outreach history is append-only.
DO $$
BEGIN
 BEGIN
  PERFORM 1 FROM security.error_event LIMIT 1;
  RAISE EXCEPTION 'Application role must not read error events';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  UPDATE sourcing.outreach_event SET occurred_at=occurred_at;
  RAISE EXCEPTION 'Outreach UPDATE should have failed';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  DELETE FROM sourcing.outreach_event;
  RAISE EXCEPTION 'Outreach DELETE should have failed';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END $$;

-- 5) Platform-level audit access requires explicit break-glass authorization.
SELECT security.set_request_context('00000000-0000-4000-8000-000000000001', NULL);
DO $$
DECLARE v_before int; v_after int; v_global int;
BEGIN
 SELECT count(*) INTO v_before FROM security.audit_event;
 IF v_before <> 0 THEN
  RAISE EXCEPTION 'Platform admin without break-glass saw % audit rows', v_before;
 END IF;
 PERFORM security.open_platform_access('Audit isolation verification break-glass test', 'req-audit-001');
 SELECT count(*) INTO v_after FROM security.audit_event;
 IF v_after < 2 THEN
  RAISE EXCEPTION 'Platform admin with break-glass expected the demo and break-glass audit rows, got %', v_after;
 END IF;
 SELECT count(*) INTO v_global FROM security.audit_event WHERE tenant_id IS NULL;
 IF v_global < 1 THEN
  RAISE EXCEPTION 'Break-glass access did not expose global audit events';
 END IF;
 PERFORM security.close_platform_access();
END $$;

-- 6) Missing request context fails safely (0 rows read, insert rejected).
SELECT set_config('app.user_id', '', true);
SELECT set_config('app.tenant_id', '', true);
DO $$
DECLARE v_cnt int;
BEGIN
 SELECT count(*) INTO v_cnt FROM security.audit_event;
 IF v_cnt <> 0 THEN
  RAISE EXCEPTION 'Missing context saw % audit rows', v_cnt;
 END IF;
 BEGIN
  INSERT INTO security.audit_event(actor_user_id, tenant_id, action_code, resource_type)
  VALUES ('00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000101', 'no.context', 'tenant');
  RAISE EXCEPTION 'Missing context insert should have failed';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END $$;

ROLLBACK;
