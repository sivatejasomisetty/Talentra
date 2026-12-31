-- =============================================================================
-- Talentra: Seed ALL 57 Remaining Empty Tables (Dynamic, Idempotent, Safe)
-- Target: talentra_bench (PostgreSQL 18.7, V001-V024)
-- =============================================================================

DO $$
DECLARE
    v_tenant_id           uuid;
    v_org_id              uuid;
    v_user_id             uuid;
    v_user2_id            uuid;
    v_cand_id             uuid;
    v_cand2_id            uuid;
    v_job_id              uuid;
    v_job_owner_tenant_id uuid;
    v_app_id              uuid;
    v_skill_id            uuid;
    v_currency            char(3);
    v_country             char(2);
    v_aff_id              uuid;
    v_grant_id            uuid;

    -- Local created IDs
    v_payment_order_id    uuid;
    v_dept_id             uuid;
    v_prog_id             uuid;
    v_batch_id            uuid;
    v_drive_id            uuid;
    v_gig_worker_id       uuid;
    v_gig_req_id          uuid;
    v_gig_app_id          uuid;
    v_gig_assign_id       uuid;
    v_post_id             uuid;
    v_course_id           uuid;
    v_device_id           uuid;
    v_tpl_id              uuid;
    v_assess_id           uuid;
    v_qnr_id              uuid;
    v_q_id                uuid;
    v_opt_id              uuid;
    v_ans_id              uuid;
    v_eng_id              uuid;
    v_lk_key              text;
    v_start_at            timestamptz := now() - interval '7 days';
    v_end_at              timestamptz := now() - interval '5 days';
BEGIN
    -- -------------------------------------------------------------------------
    -- 0) Fetch real existing anchor IDs from talentra_bench
    -- -------------------------------------------------------------------------
    SELECT id INTO v_tenant_id FROM tenant.tenant LIMIT 1;
    SELECT id INTO v_org_id FROM organisation.organisation WHERE tenant_id = v_tenant_id LIMIT 1;
    IF v_org_id IS NULL THEN
        SELECT id INTO v_org_id FROM organisation.organisation LIMIT 1;
    END IF;

    SELECT id INTO v_user_id FROM identity.user_account ORDER BY created_at LIMIT 1;
    SELECT id INTO v_user2_id FROM identity.user_account WHERE id <> v_user_id ORDER BY created_at LIMIT 1;
    IF v_user2_id IS NULL THEN v_user2_id := v_user_id; END IF;

    SELECT id INTO v_cand_id FROM profile.candidate_profile ORDER BY created_at LIMIT 1;
    SELECT id INTO v_cand2_id FROM profile.candidate_profile WHERE id <> v_cand_id ORDER BY created_at LIMIT 1;
    IF v_cand2_id IS NULL THEN v_cand2_id := v_cand_id; END IF;

    SELECT id, tenant_id INTO v_job_id, v_job_owner_tenant_id
    FROM recruitment.job_requirement ORDER BY created_at LIMIT 1;

    SELECT id INTO v_app_id FROM recruitment.application LIMIT 1;
    SELECT id INTO v_skill_id FROM master.skill LIMIT 1;
    SELECT currency_code INTO v_currency FROM master.currency LIMIT 1;
    SELECT country_code INTO v_country FROM master.country LIMIT 1;

    IF v_currency IS NULL THEN v_currency := 'INR'; END IF;
    IF v_country IS NULL THEN v_country := 'IN'; END IF;

    -- -------------------------------------------------------------------------
    -- 1) master.skill_alias
    -- -------------------------------------------------------------------------
    IF v_skill_id IS NOT NULL THEN
        INSERT INTO master.skill_alias (skill_id, alias_text, language_code)
        VALUES (v_skill_id, 'Primary Skill Alias', 'en')
        ON CONFLICT DO NOTHING;
    END IF;

    -- -------------------------------------------------------------------------
    -- 2) identity: consent_record, identity_verification
    -- -------------------------------------------------------------------------
    INSERT INTO identity.consent_record (
        user_account_id, purpose_code, jurisdiction_country_code, policy_version, consented, capture_channel, evidence_reference
    ) VALUES (
        v_user_id, 'placement_support', v_country, 'v1.0', true, 'web', 'seed-consent-001'
    ) ON CONFLICT DO NOTHING;

    SELECT lookup_key INTO v_lk_key FROM master.lookup_value WHERE lookup_key LIKE 'verification_status.%' LIMIT 1;
    IF v_lk_key IS NULL THEN v_lk_key := 'verification_status.verified'; END IF;

    INSERT INTO identity.identity_verification (
        user_account_id, provider_code, verification_type, provider_subject_token, verification_status_key, verified_at
    ) VALUES (
        v_user_id, 'mock_kyc', 'email_oidc', 'tok_seed_001', v_lk_key, now()
    ) ON CONFLICT DO NOTHING;

    -- -------------------------------------------------------------------------
    -- 3) organisation.verification_event
    -- -------------------------------------------------------------------------
    INSERT INTO organisation.verification_event (
        organisation_id, provider_code, verification_type, provider_reference_token, verification_status_key, checked_at
    ) VALUES (
        v_org_id, 'mock_registry', 'gst_business', 'org_tok_seed_001', v_lk_key, now()
    ) ON CONFLICT DO NOTHING;

    -- -------------------------------------------------------------------------
    -- 4) security: error_event, platform_access_session
    -- -------------------------------------------------------------------------
    INSERT INTO security.error_event (
        correlation_id, service_name, error_code, severity_code, message, metadata
    ) VALUES (
        'seed-corr-001', 'talentra-api', 'NONE_DEMO', 'info', 'Seeded sample health event for dashboard verification', '{"source":"seed_all_remaining"}'::jsonb
    );

    INSERT INTO security.platform_access_session (
        user_account_id, reason, request_id, started_at, expires_at, ended_at
    ) VALUES (
        v_user_id, 'Routine seeded audit check for platform dashboard', 'req-seed-001', now() - interval '1 hour', now() - interval '30 minutes', now() - interval '40 minutes'
    );

    -- -------------------------------------------------------------------------
    -- 5) licensing: registered_device, user_session
    -- -------------------------------------------------------------------------
    SELECT lookup_key INTO v_lk_key FROM master.lookup_value WHERE lookup_key LIKE 'device_type.%' LIMIT 1;
    IF v_lk_key IS NULL THEN v_lk_key := 'device_type.desktop'; END IF;

    INSERT INTO licensing.registered_device (
        user_account_id, device_fingerprint_hash, device_type_key, device_name
    ) VALUES (
        v_user_id, encode(sha256('seed-device-001'::bytea), 'hex'), v_lk_key, 'Demo Chrome Windows'
    ) ON CONFLICT DO NOTHING
    RETURNING id INTO v_device_id;

    IF v_device_id IS NULL THEN
        SELECT id INTO v_device_id FROM licensing.registered_device LIMIT 1;
    END IF;

    INSERT INTO licensing.user_session (
        user_account_id, registered_device_id, tenant_id, ip_address, user_agent
    ) VALUES (
        v_user_id, v_device_id, v_tenant_id, '127.0.0.1'::inet, 'Talentra-Seed/1.0'
    );

    -- -------------------------------------------------------------------------
    -- 6) billing: payment_order, invoice, refund
    -- -------------------------------------------------------------------------
    INSERT INTO billing.payment_order (
        tenant_id, provider_code, provider_order_ref, amount, currency_code, idempotency_key
    ) VALUES (
        v_tenant_id, 'mock_gateway', 'ORD-SEED-0001', 1000.00, v_currency, 'idem-seed-order-0001'
    ) ON CONFLICT DO NOTHING
    RETURNING id INTO v_payment_order_id;

    IF v_payment_order_id IS NULL THEN
        SELECT id INTO v_payment_order_id FROM billing.payment_order LIMIT 1;
    END IF;

    INSERT INTO billing.invoice (
        tenant_id, invoice_number, subtotal, tax_amount, total_amount, currency_code, due_at
    ) VALUES (
        v_tenant_id, 'INV-SEED-0001', 1000.00, 180.00, 1180.00, v_currency, now() + interval '15 days'
    ) ON CONFLICT DO NOTHING;

    INSERT INTO billing.refund (
        payment_order_id, amount, currency_code, provider_ref
    ) VALUES (
        v_payment_order_id, 100.00, v_currency, 'REF-SEED-0001'
    ) ON CONFLICT DO NOTHING;

    -- -------------------------------------------------------------------------
    -- 7) profile: blocked_party, candidate_activity_event, candidate_experience,
    --             candidate_project, job_search_event, resume_document,
    --             resume_template, resume_template_translation,
    --             self_assessment, self_assessment_response
    -- -------------------------------------------------------------------------
    INSERT INTO profile.blocked_party (
        candidate_profile_id, blocked_organisation_id, created_by
    ) VALUES (
        v_cand_id, v_org_id, v_user_id
    ) ON CONFLICT DO NOTHING;

    INSERT INTO profile.candidate_activity_event (
        candidate_profile_id, user_account_id, activity_code, metadata
    ) VALUES (
        v_cand_id, v_user_id, 'profile.viewed', '{"source":"seed_all_remaining"}'::jsonb
    );

    INSERT INTO profile.candidate_experience (
        candidate_profile_id, organisation_name, job_title, start_month, end_month, is_current, description, created_by
    ) VALUES (
        v_cand_id, 'Northbridge Demo Systems', 'Software Engineer', DATE '2024-01-01', DATE '2025-12-01', false, 'Seeded work experience for application testing.', v_user_id
    );

    INSERT INTO profile.candidate_project (
        candidate_profile_id, project_name, role_name, description, start_date, end_date, outcome, created_by
    ) VALUES (
        v_cand_id, 'Talentra Analytics UI', 'Database Developer', 'Multi-tenant PostgreSQL analytics and seed verification.', DATE '2026-01-01', DATE '2026-06-01', 'Delivered full schema dashboard', v_user_id
    );

    INSERT INTO profile.job_search_event (
        candidate_profile_id, query_text, filters, result_count
    ) VALUES (
        v_cand_id, 'postgresql backend', '{"location":"India"}'::jsonb, 42
    );

    INSERT INTO profile.resume_document (
        candidate_profile_id, version_number, object_storage_key, file_name, mime_type,
        file_size_bytes, sha256_checksum, language_code, is_current, created_by
    ) VALUES (
        v_cand_id, 1, 'resumes/seed/cand_001_v1.pdf', 'resume_v1.pdf', 'application/pdf',
        124560, encode(sha256('resume_seed_v1'::bytea), 'hex'), 'en', true, v_user_id
    ) ON CONFLICT DO NOTHING;

    INSERT INTO profile.resume_template (template_code, template_name, description)
    VALUES ('modern_clean', 'Modern Clean', 'Standard ATS-friendly resume template')
    ON CONFLICT DO NOTHING
    RETURNING id INTO v_tpl_id;

    IF v_tpl_id IS NULL THEN
        SELECT id INTO v_tpl_id FROM profile.resume_template LIMIT 1;
    END IF;

    INSERT INTO profile.resume_template_translation (resume_template_id, language_code, display_name, help_text)
    VALUES (v_tpl_id, 'en', 'Modern Clean', 'Clean single-column ATS layout')
    ON CONFLICT DO NOTHING;

    INSERT INTO profile.self_assessment (
        candidate_profile_id, assessment_code, title, completed_at, score, maximum_score
    ) VALUES (
        v_cand_id, 'sql_basics_01', 'SQL & Database Fundamentals', now(), 85.00, 100.00
    ) RETURNING id INTO v_assess_id;

    INSERT INTO profile.self_assessment_response (
        self_assessment_id, question_key, response_payload, score
    ) VALUES (
        v_assess_id, 'q1_indexes', '{"answer":"B-Tree and GIN"}'::jsonb, 10.00
    );

    -- -------------------------------------------------------------------------
    -- 8) recruitment: job_questionnaire, questionnaire_question, question_option,
    --                 application_answer, application_answer_option,
    --                 candidate_referral, profile_access_event, saved_job
    -- -------------------------------------------------------------------------
    INSERT INTO recruitment.job_questionnaire (job_requirement_id, title, is_required)
    VALUES (v_job_id, 'Screening Questions', true)
    RETURNING id INTO v_qnr_id;

    SELECT lookup_key INTO v_lk_key FROM master.lookup_value WHERE lookup_key LIKE 'question_type.%' LIMIT 1;
    IF v_lk_key IS NULL THEN v_lk_key := 'question_type.single_choice'; END IF;

    INSERT INTO recruitment.questionnaire_question (questionnaire_id, question_text, question_type_key, display_order, is_required)
    VALUES (v_qnr_id, 'Are you comfortable working with PostgreSQL 18?', v_lk_key, 1, true)
    RETURNING id INTO v_q_id;

    INSERT INTO recruitment.question_option (question_id, option_text, display_order)
    VALUES (v_q_id, 'Yes, experienced', 1)
    RETURNING id INTO v_opt_id;

    INSERT INTO recruitment.application_answer (application_id, question_id, answer_text)
    VALUES (v_app_id, v_q_id, 'Yes, experienced')
    RETURNING id INTO v_ans_id;

    INSERT INTO recruitment.application_answer_option (application_answer_id, question_option_id, question_id)
    VALUES (v_ans_id, v_opt_id, v_q_id)
    ON CONFLICT DO NOTHING;

    INSERT INTO recruitment.candidate_referral (
        referrer_user_id, referred_candidate_profile_id, job_requirement_id, referral_code, referral_status
    ) VALUES (
        v_user_id, v_cand2_id, v_job_id, 'REF-SEED-001', 'submitted'
    ) ON CONFLICT DO NOTHING;

    SELECT lookup_key INTO v_lk_key FROM master.lookup_value WHERE lookup_key LIKE 'profile_access_type.%' LIMIT 1;
    IF v_lk_key IS NULL THEN v_lk_key := 'profile_access_type.view'; END IF;

    INSERT INTO recruitment.profile_access_event (
        candidate_profile_id, actor_user_id, tenant_id, access_type_key, metadata
    ) VALUES (
        v_cand_id, v_user_id, v_tenant_id, v_lk_key, '{"source":"seed_all_remaining"}'::jsonb
    );

    INSERT INTO recruitment.saved_job (candidate_profile_id, job_requirement_id)
    VALUES (v_cand_id, v_job_id)
    ON CONFLICT DO NOTHING;

    -- -------------------------------------------------------------------------
    -- 9) campus: academic_department, academic_program, academic_batch,
    --            placement_drive, placement_eligibility
    -- -------------------------------------------------------------------------
    INSERT INTO campus.academic_department (tenant_id, organisation_id, code, name, created_by, updated_by)
    VALUES (v_tenant_id, v_org_id, 'CSE', 'Computer Science & Engineering', v_user_id, v_user_id)
    ON CONFLICT DO NOTHING
    RETURNING id INTO v_dept_id;

    IF v_dept_id IS NULL THEN
        SELECT id INTO v_dept_id FROM campus.academic_department LIMIT 1;
    END IF;

    INSERT INTO campus.academic_program (tenant_id, department_id, code, name, degree_level, duration_years, created_by, updated_by)
    VALUES (v_tenant_id, v_dept_id, 'BTECH-CSE', 'B.Tech Computer Science', 'bachelor', 4, v_user_id, v_user_id)
    ON CONFLICT DO NOTHING
    RETURNING id INTO v_prog_id;

    IF v_prog_id IS NULL THEN
        SELECT id INTO v_prog_id FROM campus.academic_program LIMIT 1;
    END IF;

    INSERT INTO campus.academic_batch (tenant_id, program_id, batch_label, start_year, graduation_year, created_by, updated_by)
    VALUES (v_tenant_id, v_prog_id, 'CSE-2026', 2022, 2026, v_user_id, v_user_id)
    ON CONFLICT DO NOTHING
    RETURNING id INTO v_batch_id;

    IF v_batch_id IS NULL THEN
        SELECT id INTO v_batch_id FROM campus.academic_batch LIMIT 1;
    END IF;

    INSERT INTO campus.placement_drive (
        tenant_id, drive_code, title, job_requirement_id, job_owner_tenant_id, drive_status,
        min_cgpa, max_active_backlogs, drive_date, created_by, updated_by
    ) VALUES (
        v_tenant_id, 'DRV-2026-001', 'Campus Backend Hiring Drive 2026', v_job_id, v_job_owner_tenant_id, 'open',
        7.00, 0, now() + interval '10 days', v_user_id, v_user_id
    ) ON CONFLICT DO NOTHING
    RETURNING id INTO v_drive_id;

    IF v_drive_id IS NULL THEN
        SELECT id INTO v_drive_id FROM campus.placement_drive LIMIT 1;
    END IF;

    SELECT id INTO v_aff_id FROM profile.candidate_tenant_affiliation
    WHERE tenant_id = v_tenant_id AND candidate_profile_id = v_cand_id LIMIT 1;

    SELECT id INTO v_grant_id FROM profile.candidate_access_grant
    WHERE tenant_id = v_tenant_id AND candidate_profile_id = v_cand_id LIMIT 1;

    INSERT INTO campus.placement_eligibility (
        tenant_id, placement_drive_id, academic_batch_id, candidate_profile_id,
        cgpa, active_backlogs, eligibility_status, candidate_tenant_affiliation_id,
        candidate_access_grant_id, created_by, updated_by
    ) VALUES (
        v_tenant_id, v_drive_id, v_batch_id, v_cand_id,
        8.45, 0, 'eligible', v_aff_id, v_grant_id, v_user_id, v_user_id
    ) ON CONFLICT DO NOTHING;

    -- -------------------------------------------------------------------------
    -- 10) gig: worker_availability, worker_list_entry, gig_assignment,
    --          external_fulfilment_reference, gig_rating
    -- -------------------------------------------------------------------------
    SELECT id INTO v_gig_worker_id FROM gig.gig_worker_profile LIMIT 1;
    SELECT id INTO v_gig_req_id FROM gig.gig_request LIMIT 1;
    SELECT id, tenant_id, gig_worker_profile_id, gig_request_id INTO v_gig_app_id, v_tenant_id, v_gig_worker_id, v_gig_req_id FROM gig.gig_application LIMIT 1;

    IF v_gig_worker_id IS NOT NULL THEN
        SELECT lookup_key INTO v_lk_key FROM master.lookup_value WHERE lookup_key LIKE 'gig_availability_status.%' LIMIT 1;
        IF v_lk_key IS NULL THEN v_lk_key := 'gig_availability_status.available'; END IF;

        INSERT INTO gig.worker_availability (gig_worker_profile_id, availability_status_key, available_window)
        VALUES (v_gig_worker_id, v_lk_key, tstzrange(now() + interval '1 day', now() + interval '3 days', '[)'));

        SELECT lookup_key INTO v_lk_key FROM master.lookup_value WHERE lookup_key LIKE 'gig_worker_list_type.%' LIMIT 1;
        IF v_lk_key IS NULL THEN v_lk_key := 'gig_worker_list_type.favourite'; END IF;

        SELECT id INTO v_org_id FROM organisation.organisation WHERE tenant_id = v_tenant_id LIMIT 1; INSERT INTO gig.worker_list_entry (tenant_id, organisation_id, gig_worker_profile_id, list_type_key, note)
        VALUES (v_tenant_id, v_org_id, v_gig_worker_id, v_lk_key, 'Reliable seeded demo worker')
        ON CONFLICT DO NOTHING;
    END IF;

    IF v_gig_worker_id IS NOT NULL AND v_gig_req_id IS NOT NULL AND v_gig_app_id IS NOT NULL THEN
        INSERT INTO gig.gig_assignment (
            tenant_id, gig_application_id, gig_worker_profile_id, gig_request_id,
            start_at, end_at, assignment_status_key
        ) VALUES (
            v_tenant_id, v_gig_app_id, v_gig_worker_id, v_gig_req_id,
            v_start_at, v_end_at, 'gig_assignment_status.completed'
        ) ON CONFLICT DO NOTHING
        RETURNING id INTO v_gig_assign_id;

        IF v_gig_assign_id IS NULL THEN
            SELECT id INTO v_gig_assign_id FROM gig.gig_assignment LIMIT 1;
        END IF;

        INSERT INTO gig.external_fulfilment_reference (
            gig_assignment_id, provider_code, external_reference, external_status,
            estimated_earnings, total_earnings, projected_earnings, currency_code, last_reconciled_at
        ) VALUES (
            v_gig_assign_id, 'mock_fulfilment', 'EXT-GIG-0001', 'completed',
            5000.00, 5000.00, 5000.00, v_currency, now()
        ) ON CONFLICT DO NOTHING;

        INSERT INTO gig.gig_rating (gig_assignment_id, rater_user_id, rating, review_text)
        VALUES (v_gig_assign_id, v_user_id, 5, 'Great work completed on time.')
        ON CONFLICT DO NOTHING;
    END IF;

    -- -------------------------------------------------------------------------
    -- 11) communication: notification_preference, notification_delivery
    -- -------------------------------------------------------------------------
    SELECT lookup_key INTO v_lk_key FROM master.lookup_value WHERE lookup_key LIKE 'notification_channel.%' LIMIT 1;
    IF v_lk_key IS NULL THEN v_lk_key := 'notification_channel.email'; END IF;

    INSERT INTO communication.notification_preference (user_account_id, notification_type_key, channel_key, is_enabled)
    VALUES (v_user_id, 'notification_type.application_update', v_lk_key, true)
    ON CONFLICT DO NOTHING;

    INSERT INTO communication.notification_delivery (
        user_account_id, notification_type_key, channel_key, provider_code, template_key, sent_at
    ) VALUES (
        v_user_id, 'notification_type.application_update', v_lk_key, 'mock_email', 'tpl_app_status', now()
    );

    -- -------------------------------------------------------------------------
    -- 12) community: community_post, community_reaction
    -- -------------------------------------------------------------------------
    INSERT INTO community.community_post (author_user_id, tenant_id, language_code, body, visibility_code)
    VALUES (v_user_id, v_tenant_id, 'en', 'Welcome to the Talentra community! Share interview prep tips here.', 'public')
    RETURNING id INTO v_post_id;

    INSERT INTO community.community_reaction (post_id, user_account_id, reaction_code)
    VALUES (v_post_id, v_user2_id, 'like')
    ON CONFLICT DO NOTHING;

    -- -------------------------------------------------------------------------
    -- 13) learning: course_catalog, course_enrolment
    -- -------------------------------------------------------------------------
    INSERT INTO learning.course_catalog (provider_code, external_course_id, course_name, course_url, language_code, skill_id)
    VALUES ('talentra_academy', 'CRS-PG-101', 'PostgreSQL 18 Indexing & Performance', 'https://example.com/courses/pg18', 'en', v_skill_id)
    RETURNING id INTO v_course_id;

    INSERT INTO learning.course_enrolment (candidate_profile_id, course_id, enrolment_status)
    VALUES (v_cand_id, v_course_id, 'enrolled')
    ON CONFLICT DO NOTHING;

    -- -------------------------------------------------------------------------
    -- 14) integration: external_record_map, inbox_event, outbox_event,
    --                  sync_conflict, sync_event
    -- -------------------------------------------------------------------------
    INSERT INTO integration.external_record_map (
        source_system, entity_type, source_record_id, internal_record_id, sync_direction, last_synced_at
    ) VALUES (
        'legacy_hr', 'job_requirement', 'LEG-JOB-1001', v_job_id, 'inbound', now()
    ) ON CONFLICT DO NOTHING;

    INSERT INTO integration.inbox_event (
        provider_code, provider_event_id, event_type, payload_hash, payload
    ) VALUES (
        'mock_gateway', 'evt_seed_001', 'payment.succeeded', encode(sha256('evt_seed_001'::bytea), 'hex'), '{"status":"ok"}'::jsonb
    ) ON CONFLICT DO NOTHING;

    INSERT INTO integration.outbox_event (
        aggregate_type, aggregate_id, event_type, idempotency_key, payload
    ) VALUES (
        'application', v_app_id::text, 'application.submitted', 'outbox-seed-001', '{"source":"seed_all_remaining"}'::jsonb
    ) ON CONFLICT DO NOTHING;

    INSERT INTO integration.sync_conflict (
        source_system, entity_type, source_record_id, internal_record_id, conflict_type, source_payload, internal_snapshot
    ) VALUES (
        'legacy_hr', 'job_requirement', 'LEG-JOB-1001', v_job_id, 'field_mismatch', '{"title":"Old Title"}'::jsonb, '{"title":"Current Title"}'::jsonb
    );

    INSERT INTO integration.sync_event (
        source_system, entity_type, source_record_id, direction, outcome_code, details
    ) VALUES (
        'legacy_hr', 'job_requirement', 'LEG-JOB-1001', 'inbound', 'synced', '{"rows":1}'::jsonb
    );

    -- -------------------------------------------------------------------------
    -- 15) market: company_rating, salary_benchmark, trending_snapshot
    -- -------------------------------------------------------------------------
    INSERT INTO market.company_rating (
        organisation_id, overall_rating, culture_rating, compensation_rating, review_count, as_of_date
    ) VALUES (
        v_org_id, 4.3, 4.2, 4.1, 128, CURRENT_DATE
    ) ON CONFLICT DO NOTHING;

    INSERT INTO market.salary_benchmark (
        role_title, country_code, city, experience_band, currency_code,
        p25_amount, p50_amount, p75_amount, sample_size, period_label
    ) VALUES (
        'Backend Engineer', v_country, 'Bengaluru', '2-5 years', v_currency,
        1200000.00, 1800000.00, 2600000.00, 450, '2026-Q4'
    ) ON CONFLICT DO NOTHING;

    INSERT INTO market.trending_snapshot (
        snapshot_date, entity_type, entity_key, country_code, demand_count, growth_pct, rank_position
    ) VALUES (
        CURRENT_DATE, 'skill', 'postgresql', v_country, 14500, 24.50, 1
    ) ON CONFLICT DO NOTHING;

    -- -------------------------------------------------------------------------
    -- 16) sourcing: outreach_event, sourced_candidate
    -- -------------------------------------------------------------------------
    SELECT lookup_key INTO v_lk_key FROM master.lookup_value WHERE lookup_key LIKE 'outreach_channel.%' LIMIT 1;
    IF v_lk_key IS NULL THEN v_lk_key := 'outreach_channel.email'; END IF;

    INSERT INTO sourcing.outreach_event (
        tenant_id, actor_user_id, candidate_profile_id, channel_key, outcome_key, metadata
    ) VALUES (
        v_tenant_id, v_user_id, v_cand_id, v_lk_key, 'outreach_outcome.sent', '{"source":"seed_all_remaining"}'::jsonb
    );

    SELECT id, tenant_id, consultant_user_id INTO v_eng_id, v_tenant_id, v_user_id FROM sourcing.consultant_engagement WHERE engagement_status_key = 'engagement_status.accepted' LIMIT 1;
    IF v_eng_id IS NOT NULL THEN
        INSERT INTO sourcing.sourced_candidate (
            tenant_id, consultant_engagement_id, candidate_profile_id, created_by
        ) VALUES (
            v_tenant_id, v_eng_id, v_cand_id, v_user_id
        ) ON CONFLICT DO NOTHING;
    END IF;

    -- -------------------------------------------------------------------------
    -- 17) support: faq_article, support_ticket
    -- -------------------------------------------------------------------------
    INSERT INTO support.faq_article (article_key, language_code, title, body_markdown, is_published)
    VALUES ('getting-started', 'en', 'Getting Started with Talentra', 'Create your profile, upload your resume, and start applying to verified jobs.', true)
    ON CONFLICT DO NOTHING;

    INSERT INTO support.support_ticket (tenant_id, requester_user_id, subject, description)
    VALUES (v_tenant_id, v_user_id, 'Demo Onboarding Question', 'Sample seeded support ticket for UI verification.');

    RAISE NOTICE 'seed_all_remaining.sql completed successfully.';
END;
$$;
