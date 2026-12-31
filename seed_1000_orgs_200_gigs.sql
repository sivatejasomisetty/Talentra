DO $$
DECLARE
    v_tenant_id         uuid;
    v_user_id           uuid;
    v_org_id            uuid;
    v_org_type_key      text;
    v_org_verify_key    text;
    v_service_cat_key   text;
    v_pricing_type_key  text;
    v_gig_req_status    text;
    v_gig_app_status    text;
    v_gig_assign_status text;
    v_currency          text;
    v_worker_id         uuid;
    v_req_id            uuid;
    v_app_id            uuid;
    v_start             timestamptz;
    v_end               timestamptz;
    v_i                 int;
BEGIN
    SELECT id INTO v_user_id FROM identity.user_account LIMIT 1;
    SELECT currency_code INTO v_currency FROM master.currency LIMIT 1;
    IF v_currency IS NULL THEN v_currency := 'INR'; END IF;

    -- Grab valid lookup keys dynamically
    SELECT lookup_key INTO v_org_type_key     FROM master.lookup_value WHERE lookup_key LIKE 'organisation_type.%' LIMIT 1;
    SELECT lookup_key INTO v_org_verify_key   FROM master.lookup_value WHERE lookup_key LIKE 'verification_status.%' LIMIT 1;
    SELECT lookup_key INTO v_service_cat_key  FROM master.lookup_value WHERE lookup_key LIKE 'service_category.%' OR lookup_key LIKE 'gig_service_category.%' LIMIT 1;
    SELECT lookup_key INTO v_pricing_type_key FROM master.lookup_value WHERE lookup_key LIKE 'pricing_type.%' OR lookup_key LIKE 'gig_pricing_type.%' LIMIT 1;

    SELECT lookup_key INTO v_gig_req_status FROM master.lookup_value WHERE lookup_key = 'gig_request_status.open' LIMIT 1;
    IF v_gig_req_status IS NULL THEN
        SELECT lookup_key INTO v_gig_req_status FROM master.lookup_value WHERE lookup_key LIKE 'gig_request_status.%' LIMIT 1;
    END IF;

    SELECT lookup_key INTO v_gig_app_status FROM master.lookup_value WHERE lookup_key = 'gig_application_status.accepted' LIMIT 1;
    IF v_gig_app_status IS NULL THEN
        SELECT lookup_key INTO v_gig_app_status FROM master.lookup_value WHERE lookup_key LIKE 'gig_application_status.%' LIMIT 1;
    END IF;

    SELECT lookup_key INTO v_gig_assign_status FROM master.lookup_value WHERE lookup_key = 'gig_assignment_status.completed' LIMIT 1;
    IF v_gig_assign_status IS NULL THEN
        SELECT lookup_key INTO v_gig_assign_status FROM master.lookup_value WHERE lookup_key LIKE 'gig_assignment_status.%' LIMIT 1;
    END IF;

    -- 1. Seed 1,000 Organisations
    FOR v_i IN 1..1000 LOOP
        SELECT id INTO v_tenant_id
        FROM tenant.tenant
        ORDER BY id
        OFFSET (v_i - 1) % GREATEST((SELECT count(*) FROM tenant.tenant), 1)
        LIMIT 1;

        INSERT INTO organisation.organisation (
            tenant_id, organisation_type_key, legal_name, display_name,
            verification_status_key, created_by, updated_by
        ) VALUES (
            v_tenant_id,
            v_org_type_key,
            'Seeded Organisation Legal ' || lpad(v_i::text, 4, '0') || ' Pvt Ltd',
            'Seeded Org ' || lpad(v_i::text, 4, '0'),
            v_org_verify_key,
            v_user_id,
            v_user_id
        )
        ON CONFLICT DO NOTHING;
    END LOOP;

    -- 2. Seed 200 Gig Assignments (with matching Requests & Apps)
    FOR v_i IN 1..200 LOOP
        SELECT id, tenant_id INTO v_org_id, v_tenant_id
        FROM organisation.organisation
        ORDER BY id
        OFFSET (v_i - 1) % GREATEST((SELECT count(*) FROM organisation.organisation), 1)
        LIMIT 1;

        SELECT id INTO v_worker_id
        FROM gig.gig_worker_profile
        ORDER BY id
        OFFSET (v_i - 1) % GREATEST((SELECT count(*) FROM gig.gig_worker_profile), 1)
        LIMIT 1;

        -- Staggered 4-hour windows so GiST exclusion constraint never overlaps
        v_start := TIMESTAMPTZ '2026-01-01 08:00:00+05:30' + (v_i * interval '1 day');
        v_end   := v_start + interval '4 hours';

        INSERT INTO gig.gig_request (
            tenant_id, requester_organisation_id, public_id, title, description,
            service_category_key, request_status_key,
            start_at, end_at, capacity, accepted_count,
            pricing_type_key, price_amount, currency_code,
            created_by
        ) VALUES (
            v_tenant_id, v_org_id, gen_random_uuid(),
            'Seeded Gig Request #' || lpad(v_i::text, 3, '0'),
            'Automated bulk seed gig request for analytics & benchmark testing.',
            v_service_cat_key, v_gig_req_status,
            v_start, v_end, 1, 1,
            v_pricing_type_key, 1500.00 + (v_i * 10), v_currency,
            v_user_id
        )
        RETURNING id INTO v_req_id;

        INSERT INTO gig.gig_application (
            tenant_id, gig_request_id, gig_worker_profile_id,
            application_status_key, reviewed_at, reviewed_by
        ) VALUES (
            v_tenant_id, v_req_id, v_worker_id,
            v_gig_app_status, now(), v_user_id
        )
        RETURNING id INTO v_app_id;

        INSERT INTO gig.gig_assignment (
            tenant_id, gig_application_id, gig_worker_profile_id, gig_request_id,
            start_at, end_at, assignment_status_key
        ) VALUES (
            v_tenant_id, v_app_id, v_worker_id, v_req_id,
            v_start, v_end, v_gig_assign_status
        )
        ON CONFLICT DO NOTHING;
    END LOOP;

    RAISE NOTICE 'seed_1000_orgs_200_gigs.sql completed successfully.';
END $$;
