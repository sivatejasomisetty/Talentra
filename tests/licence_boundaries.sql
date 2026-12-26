-- Existing two-device demo licence. Every change is rolled back.
BEGIN;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000004',
                                    '00000000-0000-4000-8000-000000000102');
DO $$
DECLARE
  licence uuid := '00000000-0000-4000-8000-000000000801';
  actor uuid := '00000000-0000-4000-8000-000000000004';
  employer uuid := '00000000-0000-4000-8000-000000000102';
  boundary timestamptz := now()+interval '100 days';
  n integer;
BEGIN
  INSERT INTO licensing.subscription_period(licence_id,period_start,period_end)
  VALUES (licence,boundary,boundary+interval '1 day'),
         (licence,boundary+interval '1 day',boundary+interval '2 days');
  BEGIN
    INSERT INTO licensing.subscription_period(licence_id,period_start,period_end)
    VALUES (licence,boundary+interval '12 hours',boundary+interval '36 hours');
    RAISE EXCEPTION 'Overlapping active periods accepted';
  EXCEPTION WHEN exclusion_violation THEN NULL;
  END;

  FOR n IN 1..2 LOOP
    PERFORM licensing.open_user_session(actor,employer,repeat(n::text,64)::char(64),
        'device_type.desktop','QA','127.0.0.1','QA');
  END LOOP;
  BEGIN
    PERFORM licensing.open_user_session(actor,employer,repeat('3',64)::char(64),
        'device_type.desktop','QA','127.0.0.1','QA');
    RAISE EXCEPTION 'Third active device accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Device limit reached' THEN RAISE; END IF;
  END;
  IF (SELECT count(DISTINCT registered_device_id) FROM licensing.user_session
      WHERE user_account_id=actor AND tenant_id=employer AND ended_at IS NULL) <> 2
  THEN RAISE EXCEPTION 'Failed session changed active device count'; END IF;
END $$;
ROLLBACK;
