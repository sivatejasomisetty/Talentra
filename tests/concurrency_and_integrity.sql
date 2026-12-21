-- Run on demo_seed branch as the database owner. Transaction rolls back all test changes.
BEGIN;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000102');
-- 1) Wallet debit idempotency: same request key twice must debit once.
DO $$
DECLARE v_before numeric; v_after numeric; v_id1 uuid; v_id2 uuid;
BEGIN
 SELECT available_balance INTO v_before FROM billing.wallet WHERE id='00000000-0000-4000-8000-000000000901';
 v_id1 := billing.debit_wallet('00000000-0000-4000-8000-000000000901',100,'test-idem-001',repeat('a',64),'00000000-0000-4000-8000-000000000004');
 v_id2 := billing.debit_wallet('00000000-0000-4000-8000-000000000901',100,'test-idem-001',repeat('a',64),'00000000-0000-4000-8000-000000000004');
 SELECT available_balance INTO v_after FROM billing.wallet WHERE id='00000000-0000-4000-8000-000000000901';
 IF v_id1<>v_id2 OR v_after<>v_before-100 THEN RAISE EXCEPTION 'Wallet idempotency test failed'; END IF;
END $$;

-- 2) Reusing the same idempotency key for different parameters must fail.
DO $$
BEGIN
 BEGIN
  PERFORM billing.debit_wallet('00000000-0000-4000-8000-000000000901',50,'test-idem-001',repeat('b',64),'00000000-0000-4000-8000-000000000004');
  RAISE EXCEPTION 'Expected idempotency conflict was not raised';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM='Expected idempotency conflict was not raised' THEN RAISE; END IF;
 END;
END $$;

-- 3) Stale row_version must be rejected (the demo application has row_version=1).
DO $$
BEGIN
 BEGIN
  UPDATE recruitment.application SET row_version=1,cover_note='stale write attempt'
  WHERE id='00000000-0000-4000-8000-000000000501';
  RAISE EXCEPTION 'Expected stale version error was not raised';
 EXCEPTION WHEN serialization_failure THEN NULL;
 END;
END $$;

-- 4) Job requirements enforce optimistic locking and legal status transitions.
DO $$
DECLARE v_version integer;
BEGIN
 SELECT row_version INTO STRICT v_version
 FROM recruitment.job_requirement
 WHERE id='00000000-0000-4000-8000-000000000401';

 BEGIN
  UPDATE recruitment.job_requirement
  SET row_version=v_version
  WHERE id='00000000-0000-4000-8000-000000000401';
  RAISE EXCEPTION 'Expected stale job version to fail';
 EXCEPTION WHEN serialization_failure THEN NULL;
 END;

 UPDATE recruitment.job_requirement
 SET job_status_key='job_status.paused', row_version=v_version+1
 WHERE id='00000000-0000-4000-8000-000000000401';

 BEGIN
  UPDATE recruitment.job_requirement
  SET job_status_key='job_status.draft', row_version=v_version+2
  WHERE id='00000000-0000-4000-8000-000000000401';
  RAISE EXCEPTION 'Expected invalid job status transition to fail';
 EXCEPTION WHEN check_violation THEN NULL;
 END;

 UPDATE recruitment.job_requirement
 SET job_status_key='job_status.published', row_version=v_version+2
 WHERE id='00000000-0000-4000-8000-000000000401';
END $$;

-- 5) Ledger currency must match its wallet and append-only rows reject mutation.
DO $$
BEGIN
 BEGIN
  INSERT INTO billing.wallet_ledger_entry(
   wallet_id,currency_code,entry_type_key,amount,balance_after,
   idempotency_key,request_hash,created_by
  ) VALUES (
   '00000000-0000-4000-8000-000000000901','USD','wallet_entry_type.credit',
   1,5001,'test-wrong-wallet-currency',repeat('c',64),
   '00000000-0000-4000-8000-000000000004'
  );
  RAISE EXCEPTION 'Expected mismatched wallet currency to fail';
 EXCEPTION WHEN foreign_key_violation THEN NULL;
 END;

 BEGIN
  UPDATE billing.wallet_ledger_entry
  SET amount=amount
  WHERE wallet_id='00000000-0000-4000-8000-000000000901'
    AND idempotency_key='demo-opening-credit';
  RAISE EXCEPTION 'Expected wallet ledger mutation to fail';
 EXCEPTION WHEN restrict_violation THEN NULL;
 END;

 BEGIN
  UPDATE security.audit_event
  SET action_code=action_code
  WHERE action_code='demo.seed.created'
    AND resource_id='00000000-0000-4000-8000-000000000102';
  RAISE EXCEPTION 'Expected audit event mutation to fail';
 EXCEPTION WHEN restrict_violation THEN NULL;
 END;

 IF NOT EXISTS (
  SELECT 1 FROM recruitment.application_status_event
  WHERE application_id='00000000-0000-4000-8000-000000000501'
 ) THEN
  RAISE EXCEPTION 'Demo application status history is missing';
 END IF;
 BEGIN
  UPDATE recruitment.application_status_event
  SET note=note
  WHERE application_id='00000000-0000-4000-8000-000000000501';
  RAISE EXCEPTION 'Expected application status history mutation to fail';
 EXCEPTION WHEN restrict_violation THEN NULL;
 END;
END $$;

ROLLBACK;
