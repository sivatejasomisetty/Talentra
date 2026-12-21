-- Assert that the demo fixture represents connected, useful business workflows.
-- Run after all migrations and seed/demo_seed.sql on a disposable demo database.
DO $$
DECLARE
    v_application_count integer;
    v_ledger_balance numeric(16,2);
    v_wallet_balance numeric(16,2);
    v_funnel_count bigint;
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM profile.candidate_profile cp
        JOIN identity.user_account ua ON ua.id = cp.user_account_id
        WHERE cp.id = '00000000-0000-4000-8000-000000000301'
          AND ua.email = 'candidate@example.invalid'
    ) THEN
        RAISE EXCEPTION 'Demo candidate profile and reserved email are missing';
    END IF;

    SELECT count(*) INTO v_application_count
    FROM recruitment.application a
    JOIN recruitment.job_requirement j
      ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
    JOIN profile.candidate_profile cp ON cp.id = a.candidate_profile_id
    WHERE a.id = '00000000-0000-4000-8000-000000000501'
      AND j.public_id = 'NILA-SWE-BLR-2026-001'
      AND a.application_status_key = 'application_status.applied';
    IF v_application_count <> 1 THEN
        RAISE EXCEPTION 'Canonical candidate-to-employer application workflow is incomplete';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM recruitment.job_team_member tm
        JOIN tenant.tenant_membership m
          ON m.tenant_id = tm.tenant_id AND m.user_account_id = tm.user_account_id
        WHERE tm.job_requirement_id = '00000000-0000-4000-8000-000000000401'
          AND tm.user_account_id = '00000000-0000-4000-8000-000000000005'
          AND tm.revoked_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Recruiter is not actively assigned to the demo job';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM recruitment.application_visibility_grant vg
        WHERE vg.application_id = '00000000-0000-4000-8000-000000000501'
          AND vg.tenant_id = '00000000-0000-4000-8000-000000000101'
          AND vg.revoked_at IS NULL
          AND (vg.expires_at IS NULL OR vg.expires_at > now())
    ) THEN
        RAISE EXCEPTION 'Candidate-approved university visibility grant is missing or inactive';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM sourcing.consultant_engagement ce
        WHERE ce.id = '00000000-0000-4000-8000-000000000602'
          AND ce.engagement_status_key = 'engagement_status.accepted'
          AND ce.accepted_at IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'Consultant sourcing engagement is not accepted';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM gig.gig_application ga
        JOIN gig.gig_request gr ON gr.id = ga.gig_request_id AND gr.tenant_id = ga.tenant_id
        JOIN gig.gig_worker_profile gw ON gw.id = ga.gig_worker_profile_id
        WHERE ga.id = '00000000-0000-4000-8000-000000000703'
          AND gr.capacity >= gr.accepted_count
    ) THEN
        RAISE EXCEPTION 'Gig request/application/worker relationship is invalid or over capacity';
    END IF;

    SELECT w.available_balance, COALESCE(sum(le.amount), 0)
      INTO v_wallet_balance, v_ledger_balance
    FROM billing.wallet w
    LEFT JOIN billing.wallet_ledger_entry le ON le.wallet_id = w.id
    WHERE w.id = '00000000-0000-4000-8000-000000000901'
    GROUP BY w.id, w.available_balance;
    IF v_wallet_balance IS DISTINCT FROM v_ledger_balance THEN
        RAISE EXCEPTION 'Demo wallet cached balance does not match its ledger';
    END IF;

    SELECT total_applications INTO v_funnel_count
    FROM analytics.v_job_funnel
    WHERE tenant_id = '00000000-0000-4000-8000-000000000102'
      AND job_requirement_id = '00000000-0000-4000-8000-000000000401';
    IF v_funnel_count IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'Job funnel view does not report the expected demo application';
    END IF;
END
$$;

\echo 'Business workflow smoke checks passed.'
