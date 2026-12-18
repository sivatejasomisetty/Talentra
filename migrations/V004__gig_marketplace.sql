-- Gig is intentionally separate from standard recruitment: its availability and fulfilment semantics differ.
CREATE TABLE gig.gig_worker_profile (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL UNIQUE REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    public_name varchar(150) NOT NULL, bio text, home_country_code char(2) REFERENCES master.country(country_code),
    worker_status_key text NOT NULL DEFAULT 'gig_worker_status.active' REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE gig.gig_service_offering (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), gig_worker_profile_id uuid NOT NULL REFERENCES gig.gig_worker_profile(id) ON DELETE RESTRICT,
    category_key text NOT NULL REFERENCES master.lookup_value(lookup_key), title varchar(180) NOT NULL, description text,
    rate_amount numeric(14,2) NOT NULL CHECK(rate_amount >= 0), currency_code char(3) NOT NULL REFERENCES master.currency(currency_code),
    rate_unit_key text NOT NULL REFERENCES master.lookup_value(lookup_key), is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_gig_service_category ON gig.gig_service_offering(category_key,is_active);
CREATE TABLE gig.worker_availability (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), gig_worker_profile_id uuid NOT NULL REFERENCES gig.gig_worker_profile(id) ON DELETE RESTRICT,
    availability_status_key text NOT NULL REFERENCES master.lookup_value(lookup_key), available_window tstzrange NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(), CHECK(NOT isempty(available_window)), CHECK(lower_inc(available_window) AND NOT upper_inc(available_window))
);
ALTER TABLE gig.worker_availability ADD CONSTRAINT ex_worker_availability_no_overlap
 EXCLUDE USING gist(gig_worker_profile_id WITH =, available_window WITH &&) WHERE (availability_status_key='gig_availability_status.available');
CREATE TABLE gig.gig_request (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    requester_organisation_id uuid NOT NULL, public_id varchar(40) NOT NULL UNIQUE, title varchar(200) NOT NULL, description text NOT NULL,
    service_category_key text NOT NULL REFERENCES master.lookup_value(lookup_key), request_status_key text NOT NULL DEFAULT 'gig_request_status.open' REFERENCES master.lookup_value(lookup_key),
    start_at timestamptz NOT NULL, end_at timestamptz NOT NULL, capacity integer NOT NULL DEFAULT 1 CHECK(capacity > 0), accepted_count integer NOT NULL DEFAULT 0 CHECK(accepted_count >= 0),
    pricing_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key), price_amount numeric(14,2) NOT NULL CHECK(price_amount >= 0), currency_code char(3) NOT NULL REFERENCES master.currency(currency_code),
    external_fulfilment_required boolean NOT NULL DEFAULT true, created_at timestamptz NOT NULL DEFAULT now(), created_by uuid REFERENCES identity.user_account(id),
    updated_at timestamptz NOT NULL DEFAULT now(), CHECK(end_at > start_at), CHECK(accepted_count <= capacity),
    FOREIGN KEY(requester_organisation_id,tenant_id) REFERENCES organisation.organisation(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(id,tenant_id)
);
CREATE INDEX idx_gig_request_tenant_status_window ON gig.gig_request(tenant_id,request_status_key,start_at);
CREATE INDEX idx_gig_request_public_open ON gig.gig_request(start_at) WHERE request_status_key='gig_request_status.open';
CREATE TABLE gig.gig_application (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    gig_request_id uuid NOT NULL, gig_worker_profile_id uuid NOT NULL REFERENCES gig.gig_worker_profile(id) ON DELETE RESTRICT,
    application_status_key text NOT NULL DEFAULT 'gig_application_status.applied' REFERENCES master.lookup_value(lookup_key),
    cover_note text, applied_at timestamptz NOT NULL DEFAULT now(), reviewed_at timestamptz, reviewed_by uuid REFERENCES identity.user_account(id),
    FOREIGN KEY(gig_request_id,tenant_id) REFERENCES gig.gig_request(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(gig_request_id,gig_worker_profile_id), UNIQUE(id,tenant_id)
);
CREATE INDEX idx_gig_application_request_status ON gig.gig_application(gig_request_id,application_status_key,applied_at);
CREATE TABLE gig.gig_assignment (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    gig_application_id uuid NOT NULL UNIQUE, gig_worker_profile_id uuid NOT NULL REFERENCES gig.gig_worker_profile(id) ON DELETE RESTRICT,
    gig_request_id uuid NOT NULL, start_at timestamptz NOT NULL, end_at timestamptz NOT NULL,
    assignment_status_key text NOT NULL DEFAULT 'gig_assignment_status.assigned' REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), CHECK(end_at > start_at),
    FOREIGN KEY(gig_application_id,tenant_id) REFERENCES gig.gig_application(id,tenant_id) ON DELETE RESTRICT,
    FOREIGN KEY(gig_request_id,tenant_id) REFERENCES gig.gig_request(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(id,tenant_id)
);
ALTER TABLE gig.gig_assignment ADD CONSTRAINT ex_gig_assignment_worker_overlap
 EXCLUDE USING gist(gig_worker_profile_id WITH =, tstzrange(start_at,end_at,'[)') WITH &&)
 WHERE (assignment_status_key IN ('gig_assignment_status.assigned','gig_assignment_status.in_progress'));
CREATE INDEX idx_gig_assignment_request_status ON gig.gig_assignment(gig_request_id,assignment_status_key);
CREATE TABLE gig.worker_list_entry (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    organisation_id uuid NOT NULL, gig_worker_profile_id uuid NOT NULL REFERENCES gig.gig_worker_profile(id) ON DELETE RESTRICT,
    list_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key), note varchar(500), created_at timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY(organisation_id,tenant_id) REFERENCES organisation.organisation(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(organisation_id,gig_worker_profile_id,list_type_key)
);
CREATE TABLE gig.gig_rating (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), gig_assignment_id uuid NOT NULL REFERENCES gig.gig_assignment(id) ON DELETE RESTRICT,
    rater_user_id uuid NOT NULL REFERENCES identity.user_account(id), rating smallint NOT NULL CHECK(rating BETWEEN 1 AND 5),
    review_text varchar(1500), created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(gig_assignment_id,rater_user_id)
);
CREATE TABLE gig.external_fulfilment_reference (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), gig_assignment_id uuid NOT NULL UNIQUE REFERENCES gig.gig_assignment(id) ON DELETE RESTRICT,
    provider_code varchar(80) NOT NULL, external_reference varchar(180) NOT NULL, external_status varchar(80),
    estimated_earnings numeric(14,2), total_earnings numeric(14,2), projected_earnings numeric(14,2), currency_code char(3) REFERENCES master.currency(currency_code),
    last_reconciled_at timestamptz, raw_payload_hash char(64), created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE(provider_code,external_reference)
);

-- Accept one application atomically. Request row lock serialises capacity decisions; exclusion constraint blocks worker overlap.
CREATE OR REPLACE FUNCTION gig.accept_gig_application(p_application_id uuid, p_reviewer_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,gig,master,identity AS $$
DECLARE v_app gig.gig_application%ROWTYPE; v_request gig.gig_request%ROWTYPE; v_assignment_id uuid;
BEGIN
  SELECT * INTO v_app FROM gig.gig_application WHERE id=p_application_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Gig application not found' USING ERRCODE='P0002'; END IF;
  SELECT * INTO v_request FROM gig.gig_request WHERE id=v_app.gig_request_id FOR UPDATE;
  IF v_app.application_status_key <> 'gig_application_status.applied' THEN RAISE EXCEPTION 'Application is not pending'; END IF;
  IF v_request.request_status_key <> 'gig_request_status.open' OR v_request.accepted_count >= v_request.capacity THEN RAISE EXCEPTION 'Gig request is not available'; END IF;
  UPDATE gig.gig_request SET accepted_count=accepted_count+1, updated_at=now() WHERE id=v_request.id;
  INSERT INTO gig.gig_assignment(tenant_id,gig_application_id,gig_worker_profile_id,gig_request_id,start_at,end_at)
   VALUES(v_app.tenant_id,v_app.id,v_app.gig_worker_profile_id,v_request.id,v_request.start_at,v_request.end_at) RETURNING id INTO v_assignment_id;
  UPDATE gig.gig_application SET application_status_key='gig_application_status.accepted', reviewed_at=now(), reviewed_by=p_reviewer_id WHERE id=v_app.id;
  RETURN v_assignment_id;
END $$;
