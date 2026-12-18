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
ROLLBACK;
