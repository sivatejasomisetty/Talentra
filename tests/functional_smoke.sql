-- Run after migrations + seed/demo_seed.sql. Execute as the migration owner or an appropriately authorised test role.
\echo '=== Reference values ==='
SELECT count(*) AS lookup_values FROM master.lookup_value;
SELECT count(*) AS active_roles FROM security.role_definition WHERE is_active;
\echo '=== Demo stakeholder records ==='
SELECT tenant_code,tenant_name,tenant_type_key FROM tenant.tenant WHERE tenant_code LIKE 'DEMO-%' ORDER BY tenant_code;
SELECT count(*) AS candidate_profiles FROM profile.candidate_profile;
SELECT count(*) AS jobs FROM recruitment.job_requirement;
SELECT count(*) AS applications FROM recruitment.application;
SELECT count(*) AS application_status_events FROM recruitment.application_status_event;
\echo '=== Check key relationships ==='
SELECT count(*) AS orphan_applications
FROM recruitment.application a
LEFT JOIN recruitment.job_requirement j ON j.id=a.job_requirement_id AND j.tenant_id=a.tenant_id
LEFT JOIN profile.candidate_profile c ON c.id=a.candidate_profile_id
WHERE j.id IS NULL OR c.id IS NULL;
SELECT count(*) AS invalid_active_gig_capacity
FROM gig.gig_request WHERE accepted_count > capacity;
SELECT id AS wallet_id,available_balance FROM billing.wallet;
SELECT * FROM analytics.v_job_funnel;
