CREATE TABLE billing.wallet (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    owner_organisation_id uuid, currency_code char(3) NOT NULL REFERENCES master.currency(currency_code), wallet_status_key text NOT NULL DEFAULT 'wallet_status.active' REFERENCES master.lookup_value(lookup_key),
    available_balance numeric(16,2) NOT NULL DEFAULT 0 CHECK(available_balance >= 0), created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY(owner_organisation_id,tenant_id) REFERENCES organisation.organisation(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(tenant_id,currency_code), UNIQUE(id,tenant_id)
);
CREATE TABLE billing.wallet_ledger_entry (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), wallet_id uuid NOT NULL REFERENCES billing.wallet(id) ON DELETE RESTRICT,
    entry_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key), amount numeric(16,2) NOT NULL CHECK(amount <> 0),
    balance_after numeric(16,2) NOT NULL CHECK(balance_after >= 0), idempotency_key varchar(160) NOT NULL,
    request_hash char(64) NOT NULL CHECK(request_hash ~ '^[0-9a-f]{64}$'), reference_type varchar(80), reference_id varchar(180), reversal_of_id uuid REFERENCES billing.wallet_ledger_entry(id),
    created_at timestamptz NOT NULL DEFAULT now(), created_by uuid REFERENCES identity.user_account(id),
    UNIQUE(wallet_id,idempotency_key), UNIQUE(id,wallet_id)
);
CREATE INDEX idx_wallet_ledger_time ON billing.wallet_ledger_entry(wallet_id,created_at DESC);
CREATE OR REPLACE FUNCTION billing.debit_wallet(p_wallet_id uuid,p_amount numeric,p_idempotency_key text,p_request_hash text,p_actor_id uuid,p_reference_type text DEFAULT NULL,p_reference_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,billing,master,identity AS $$
DECLARE v_wallet billing.wallet%ROWTYPE; v_entry uuid; v_existing billing.wallet_ledger_entry%ROWTYPE;
BEGIN
 IF p_amount <= 0 THEN RAISE EXCEPTION 'Debit amount must be positive'; END IF;
 SELECT * INTO v_wallet FROM billing.wallet WHERE id=p_wallet_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Wallet not found' USING ERRCODE='P0002'; END IF;
 SELECT * INTO v_existing FROM billing.wallet_ledger_entry WHERE wallet_id=p_wallet_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
   IF v_existing.request_hash <> p_request_hash THEN RAISE EXCEPTION 'Idempotency key reused with different request'; END IF;
   RETURN v_existing.id;
 END IF;
 IF v_wallet.wallet_status_key <> 'wallet_status.active' OR v_wallet.available_balance < p_amount THEN RAISE EXCEPTION 'Wallet unavailable or insufficient balance'; END IF;
 UPDATE billing.wallet SET available_balance=available_balance-p_amount,updated_at=now() WHERE id=p_wallet_id;
 INSERT INTO billing.wallet_ledger_entry(wallet_id,entry_type_key,amount,balance_after,idempotency_key,request_hash,reference_type,reference_id,created_by)
 VALUES(p_wallet_id,'wallet_entry_type.debit',-p_amount,v_wallet.available_balance-p_amount,p_idempotency_key,p_request_hash,p_reference_type,p_reference_id,p_actor_id)
 RETURNING id INTO v_entry;
 RETURN v_entry;
END $$;

CREATE TABLE billing.subscription_plan (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), plan_code varchar(60) NOT NULL UNIQUE, plan_name varchar(120) NOT NULL,
    monthly_price numeric(14,2) NOT NULL CHECK(monthly_price >= 0), currency_code char(3) NOT NULL REFERENCES master.currency(currency_code),
    entitlements jsonb NOT NULL DEFAULT '{}'::jsonb, is_active boolean NOT NULL DEFAULT true
);
CREATE TABLE billing.payment_order (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    provider_code varchar(60) NOT NULL, provider_order_ref varchar(180), amount numeric(14,2) NOT NULL CHECK(amount > 0), currency_code char(3) NOT NULL REFERENCES master.currency(currency_code),
    payment_status_key text NOT NULL DEFAULT 'payment_status.created' REFERENCES master.lookup_value(lookup_key), idempotency_key varchar(160) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), UNIQUE(tenant_id,idempotency_key), UNIQUE(provider_code,provider_order_ref)
);
CREATE TABLE billing.invoice (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    invoice_number varchar(80) NOT NULL, invoice_status_key text NOT NULL DEFAULT 'invoice_status.issued' REFERENCES master.lookup_value(lookup_key),
    subtotal numeric(14,2) NOT NULL CHECK(subtotal >= 0), tax_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK(tax_amount >= 0), total_amount numeric(14,2) NOT NULL CHECK(total_amount >= 0),
    currency_code char(3) NOT NULL REFERENCES master.currency(currency_code), issued_at timestamptz NOT NULL DEFAULT now(), due_at timestamptz, UNIQUE(tenant_id,invoice_number)
);
CREATE TABLE billing.refund (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), payment_order_id uuid NOT NULL REFERENCES billing.payment_order(id) ON DELETE RESTRICT,
    amount numeric(14,2) NOT NULL CHECK(amount > 0), currency_code char(3) NOT NULL REFERENCES master.currency(currency_code),
    refund_status_key text NOT NULL DEFAULT 'refund_status.requested' REFERENCES master.lookup_value(lookup_key), provider_ref varchar(180), created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE licensing.licence (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    plan_id uuid NOT NULL REFERENCES billing.subscription_plan(id) ON DELETE RESTRICT,
    licence_status_key text NOT NULL DEFAULT 'licence_status.active' REFERENCES master.lookup_value(lookup_key),
    maximum_users integer NOT NULL CHECK(maximum_users > 0), maximum_devices_per_user integer NOT NULL DEFAULT 2 CHECK(maximum_devices_per_user > 0),
    created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(id,tenant_id)
);
CREATE TABLE licensing.subscription_period (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), licence_id uuid NOT NULL REFERENCES licensing.licence(id) ON DELETE RESTRICT,
    period_start timestamptz NOT NULL, period_end timestamptz NOT NULL,
    period_status_key text NOT NULL DEFAULT 'subscription_period_status.active' REFERENCES master.lookup_value(lookup_key),
    CHECK(period_end > period_start)
);
ALTER TABLE licensing.subscription_period ADD CONSTRAINT ex_subscription_period_no_overlap
 EXCLUDE USING gist(licence_id WITH =, tstzrange(period_start,period_end,'[)') WITH &&)
 WHERE(period_status_key='subscription_period_status.active');
CREATE TABLE licensing.seat_allocation (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    licence_id uuid NOT NULL, user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    allocated_at timestamptz NOT NULL DEFAULT now(), released_at timestamptz, allocated_by uuid REFERENCES identity.user_account(id),
    FOREIGN KEY(licence_id,tenant_id) REFERENCES licensing.licence(id,tenant_id) ON DELETE RESTRICT,
    FOREIGN KEY(tenant_id,user_account_id) REFERENCES tenant.tenant_membership(tenant_id,user_account_id) ON DELETE RESTRICT,
    CHECK(released_at IS NULL OR released_at >= allocated_at)
);
CREATE UNIQUE INDEX uq_seat_allocation_active_user ON licensing.seat_allocation(licence_id,user_account_id) WHERE released_at IS NULL;
CREATE INDEX idx_seat_allocation_licence_active ON licensing.seat_allocation(licence_id) WHERE released_at IS NULL;
CREATE OR REPLACE FUNCTION licensing.allocate_seat(p_licence_id uuid,p_tenant_id uuid,p_user_id uuid,p_actor_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,licensing,identity AS $$
DECLARE v_lic licensing.licence%ROWTYPE; v_count integer; v_id uuid;
BEGIN
 SELECT * INTO v_lic FROM licensing.licence WHERE id=p_licence_id AND tenant_id=p_tenant_id FOR UPDATE;
 IF NOT FOUND OR v_lic.licence_status_key <> 'licence_status.active' THEN RAISE EXCEPTION 'Active licence not found'; END IF;
 SELECT id INTO v_id FROM licensing.seat_allocation WHERE licence_id=p_licence_id AND user_account_id=p_user_id AND released_at IS NULL;
 IF FOUND THEN RETURN v_id; END IF;
 SELECT count(*) INTO v_count FROM licensing.seat_allocation WHERE licence_id=p_licence_id AND released_at IS NULL;
 IF v_count >= v_lic.maximum_users THEN RAISE EXCEPTION 'Licence seat limit reached'; END IF;
 INSERT INTO licensing.seat_allocation(tenant_id,licence_id,user_account_id,allocated_by) VALUES(p_tenant_id,p_licence_id,p_user_id,p_actor_id) RETURNING id INTO v_id;
 RETURN v_id;
END $$;

CREATE TABLE licensing.registered_device (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    device_fingerprint_hash char(64) NOT NULL, device_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    device_name varchar(160), first_seen_at timestamptz NOT NULL DEFAULT now(), last_seen_at timestamptz NOT NULL DEFAULT now(), revoked_at timestamptz,
    UNIQUE(user_account_id,device_fingerprint_hash)
);
CREATE TABLE licensing.user_session (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    registered_device_id uuid NOT NULL REFERENCES licensing.registered_device(id) ON DELETE RESTRICT,
    tenant_id uuid REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    started_at timestamptz NOT NULL DEFAULT now(), last_activity_at timestamptz NOT NULL DEFAULT now(), ended_at timestamptz,
    end_reason_key text REFERENCES master.lookup_value(lookup_key), ip_address inet, user_agent varchar(500)
);
CREATE INDEX idx_user_session_active ON licensing.user_session(user_account_id,registered_device_id) WHERE ended_at IS NULL;
-- Backend should lock the active licence row, count unique active devices for this user, enforce max_devices_per_user,
-- and insert/update session in one transaction. Do not allow clients to write sessions directly.
