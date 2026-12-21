-- V024: Close the final 3 business-logic edge cases.
-- 1) recruitment.job_requirement state-transition & row_version guard
-- 2) gig.gig_assignment state-transition guard + request capacity release on cancel
-- 3) billing.wallet_ledger_entry composite currency FK matching billing.wallet

-- ============================================================
-- 1) recruitment.job_requirement: optimistic lock + valid transitions
-- ============================================================
CREATE OR REPLACE FUNCTION recruitment.validate_job_requirement_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, recruitment
AS $$
BEGIN
    IF NEW.row_version <> OLD.row_version + 1 THEN
        RAISE EXCEPTION 'Stale job_requirement version: expected row_version %', OLD.row_version + 1
            USING ERRCODE = '40001';
    END IF;

    IF NEW.job_status_key <> OLD.job_status_key AND NOT (
        (OLD.job_status_key = 'job_status.draft'     AND NEW.job_status_key IN ('job_status.published', 'job_status.closed')) OR
        (OLD.job_status_key = 'job_status.published' AND NEW.job_status_key IN ('job_status.paused', 'job_status.closed', 'job_status.filled')) OR
        (OLD.job_status_key = 'job_status.paused'    AND NEW.job_status_key IN ('job_status.published', 'job_status.closed', 'job_status.filled'))
    ) THEN
        RAISE EXCEPTION 'Invalid job status transition: % -> %', OLD.job_status_key, NEW.job_status_key
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_job_requirement_validate_update ON recruitment.job_requirement;
CREATE TRIGGER trg_job_requirement_validate_update
    BEFORE UPDATE ON recruitment.job_requirement
    FOR EACH ROW EXECUTE FUNCTION recruitment.validate_job_requirement_update();

-- ============================================================
-- 2) gig.gig_assignment: valid transitions + release capacity on cancel
-- ============================================================
CREATE OR REPLACE FUNCTION gig.validate_and_sync_gig_assignment()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, gig
AS $$
BEGIN
    IF NEW.assignment_status_key <> OLD.assignment_status_key AND NOT (
        (OLD.assignment_status_key = 'gig_assignment_status.assigned'
            AND NEW.assignment_status_key IN ('gig_assignment_status.in_progress', 'gig_assignment_status.completed', 'gig_assignment_status.cancelled')) OR
        (OLD.assignment_status_key = 'gig_assignment_status.in_progress'
            AND NEW.assignment_status_key IN ('gig_assignment_status.completed', 'gig_assignment_status.cancelled'))
    ) THEN
        RAISE EXCEPTION 'Invalid gig assignment status transition: % -> %',
            OLD.assignment_status_key, NEW.assignment_status_key
            USING ERRCODE = 'check_violation';
    END IF;

    -- Free up capacity and reopen the gig request if a previously active assignment is cancelled
    IF NEW.assignment_status_key = 'gig_assignment_status.cancelled'
       AND OLD.assignment_status_key IN ('gig_assignment_status.assigned', 'gig_assignment_status.in_progress') THEN
        UPDATE gig.gig_request
           SET accepted_count = GREATEST(accepted_count - 1, 0),
               request_status_key = CASE
                   WHEN request_status_key = 'gig_request_status.filled' THEN 'gig_request_status.open'
                   ELSE request_status_key
               END,
               updated_at = now()
         WHERE id = NEW.gig_request_id
           AND tenant_id = NEW.tenant_id;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_gig_assignment_validate_and_sync ON gig.gig_assignment;
CREATE TRIGGER trg_gig_assignment_validate_and_sync
    BEFORE UPDATE OF assignment_status_key ON gig.gig_assignment
    FOR EACH ROW EXECUTE FUNCTION gig.validate_and_sync_gig_assignment();

-- ============================================================
-- 3) billing.wallet_ledger_entry: strict composite currency FK
-- ============================================================
ALTER TABLE billing.wallet
    ADD CONSTRAINT uq_wallet_id_currency UNIQUE (id, currency_code);

ALTER TABLE billing.wallet_ledger_entry
    ADD COLUMN currency_code char(3) REFERENCES master.currency(currency_code);

-- Temporarily bypass V023 append-only trigger to backfill currency_code on existing rows
BEGIN;

ALTER TABLE billing.wallet_ledger_entry
    DISABLE TRIGGER trg_wallet_ledger_immutable;

UPDATE billing.wallet_ledger_entry e
   SET currency_code = w.currency_code
  FROM billing.wallet w
 WHERE w.id = e.wallet_id
   AND e.currency_code IS NULL;

ALTER TABLE billing.wallet_ledger_entry
    ENABLE TRIGGER trg_wallet_ledger_immutable;

ALTER TABLE billing.wallet_ledger_entry
    ALTER COLUMN currency_code SET NOT NULL,
    ADD CONSTRAINT fk_wallet_ledger_wallet_currency
        FOREIGN KEY (wallet_id, currency_code)
        REFERENCES billing.wallet(id, currency_code) ON DELETE RESTRICT;

COMMIT;

-- Sync debit_wallet() and credit_wallet() to populate currency_code
CREATE OR REPLACE FUNCTION billing.debit_wallet(
    p_wallet_id uuid, p_amount numeric, p_idempotency_key text,
    p_request_hash text, p_actor_id uuid,
    p_reference_type text DEFAULT NULL, p_reference_id text DEFAULT NULL
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, billing, security AS $$
DECLARE
    v_wallet billing.wallet%ROWTYPE;
    v_entry uuid;
    v_existing billing.wallet_ledger_entry%ROWTYPE;
BEGIN
    IF p_actor_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Actor context mismatch'; END IF;
    IF p_amount <= 0 THEN RAISE EXCEPTION 'Debit amount must be positive'; END IF;
    SELECT * INTO v_wallet FROM billing.wallet WHERE id = p_wallet_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Wallet not found' USING ERRCODE = 'P0002'; END IF;
    IF NOT (security.has_tenant_role(v_wallet.tenant_id, 'tenant_admin')
            OR security.has_tenant_role(v_wallet.tenant_id, 'billing_admin')
            OR security.has_tenant_role(v_wallet.tenant_id, 'recruiter')) THEN
        RAISE EXCEPTION 'Wallet debit permission denied';
    END IF;
    SELECT * INTO v_existing FROM billing.wallet_ledger_entry
     WHERE wallet_id = p_wallet_id AND idempotency_key = p_idempotency_key;
    IF FOUND THEN
        IF v_existing.request_hash <> p_request_hash THEN RAISE EXCEPTION 'Idempotency key reused with different request'; END IF;
        RETURN v_existing.id;
    END IF;
    IF v_wallet.wallet_status_key <> 'wallet_status.active' OR v_wallet.available_balance < p_amount THEN
        RAISE EXCEPTION 'Wallet unavailable or insufficient balance';
    END IF;
    UPDATE billing.wallet SET available_balance = available_balance - p_amount, updated_at = now() WHERE id = p_wallet_id;
    INSERT INTO billing.wallet_ledger_entry(
        wallet_id, currency_code, entry_type_key, amount, balance_after,
        idempotency_key, request_hash, reference_type, reference_id, created_by
    ) VALUES (
        p_wallet_id, v_wallet.currency_code, 'wallet_entry_type.debit', -p_amount,
        v_wallet.available_balance - p_amount, p_idempotency_key, p_request_hash,
        p_reference_type, p_reference_id, p_actor_id
    ) RETURNING id INTO v_entry;
    RETURN v_entry;
END;
$$;

CREATE OR REPLACE FUNCTION billing.credit_wallet(
    p_wallet_id uuid, p_amount numeric, p_idempotency_key text,
    p_request_hash text, p_actor_id uuid,
    p_reference_type text DEFAULT NULL, p_reference_id text DEFAULT NULL
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, billing, security AS $$
DECLARE
    v_wallet billing.wallet%ROWTYPE;
    v_entry uuid;
    v_existing billing.wallet_ledger_entry%ROWTYPE;
BEGIN
    IF p_actor_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Actor context mismatch'; END IF;
    IF p_amount <= 0 THEN RAISE EXCEPTION 'Credit amount must be positive'; END IF;
    SELECT * INTO v_wallet FROM billing.wallet WHERE id = p_wallet_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Wallet not found' USING ERRCODE = 'P0002'; END IF;
    IF NOT (security.has_tenant_role(v_wallet.tenant_id, 'tenant_admin')
            OR security.has_tenant_role(v_wallet.tenant_id, 'billing_admin')) THEN
        RAISE EXCEPTION 'Wallet credit permission denied';
    END IF;
    SELECT * INTO v_existing FROM billing.wallet_ledger_entry
     WHERE wallet_id = p_wallet_id AND idempotency_key = p_idempotency_key;
    IF FOUND THEN
        IF v_existing.request_hash <> p_request_hash THEN RAISE EXCEPTION 'Idempotency key reused with different request'; END IF;
        RETURN v_existing.id;
    END IF;
    UPDATE billing.wallet SET available_balance = available_balance + p_amount, updated_at = now() WHERE id = p_wallet_id;
    INSERT INTO billing.wallet_ledger_entry(
        wallet_id, currency_code, entry_type_key, amount, balance_after,
        idempotency_key, request_hash, reference_type, reference_id, created_by
    ) VALUES (
        p_wallet_id, v_wallet.currency_code, 'wallet_entry_type.credit', p_amount,
        v_wallet.available_balance + p_amount, p_idempotency_key, p_request_hash,
        p_reference_type, p_reference_id, p_actor_id
    ) RETURNING id INTO v_entry;
    RETURN v_entry;
END;
$$;