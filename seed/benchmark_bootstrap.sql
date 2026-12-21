-- Minimal independent benchmark context; do not use the demo seed on this branch.
BEGIN;
INSERT INTO identity.user_account(id,email,preferred_language) VALUES
('10000000-0000-4000-8000-000000000001','benchmark.admin@talentra.invalid','en'),
('10000000-0000-4000-8000-000000000002','benchmark.recruiter@talentra.invalid','en'),
('10000000-0000-4000-8000-000000000003','benchmark.consultant@talentra.invalid','en'),
('10000000-0000-4000-8000-000000000004','benchmark.gigworker@talentra.invalid','en'),
('10000000-0000-4000-8000-000000000005','benchmark.tpo@talentra.invalid','en')
ON CONFLICT(id) DO NOTHING;
INSERT INTO tenant.tenant(id,tenant_code,tenant_name,tenant_type_key,default_country_code) VALUES
('10000000-0000-4000-8000-000000000101','BENCH-EMP','Nila Analytics','tenant_type.employer','IN'),
('10000000-0000-4000-8000-000000000102','BENCH-UNI','Aarohan Institute of Technology','tenant_type.university','IN')
ON CONFLICT(id) DO NOTHING;
INSERT INTO tenant.tenant_membership(tenant_id,user_account_id) VALUES
('10000000-0000-4000-8000-000000000101','10000000-0000-4000-8000-000000000001'),
('10000000-0000-4000-8000-000000000101','10000000-0000-4000-8000-000000000002'),
('10000000-0000-4000-8000-000000000101','10000000-0000-4000-8000-000000000003'),
('10000000-0000-4000-8000-000000000102','10000000-0000-4000-8000-000000000005')
ON CONFLICT(tenant_id,user_account_id) DO NOTHING;
INSERT INTO tenant.tenant_role_grant(tenant_id,user_account_id,role_definition_id,granted_by)
SELECT x.tenant_id,x.user_id,r.id,x.granted_by FROM (VALUES
('10000000-0000-4000-8000-000000000101'::uuid,'10000000-0000-4000-8000-000000000001'::uuid,'10000000-0000-4000-8000-000000000001'::uuid,'tenant_admin'),
('10000000-0000-4000-8000-000000000101'::uuid,'10000000-0000-4000-8000-000000000002'::uuid,'10000000-0000-4000-8000-000000000001'::uuid,'recruiter'),
('10000000-0000-4000-8000-000000000101'::uuid,'10000000-0000-4000-8000-000000000003'::uuid,'10000000-0000-4000-8000-000000000001'::uuid,'consultant'),
('10000000-0000-4000-8000-000000000102'::uuid,'10000000-0000-4000-8000-000000000005'::uuid,'10000000-0000-4000-8000-000000000005'::uuid,'placement_officer')
) x(tenant_id,user_id,granted_by,role_code) JOIN security.role_definition r ON r.role_code=x.role_code
ON CONFLICT DO NOTHING;
INSERT INTO organisation.organisation(id,tenant_id,organisation_type_key,legal_name,display_name,registration_country_code,verification_status_key) VALUES
('10000000-0000-4000-8000-000000000201','10000000-0000-4000-8000-000000000101','organisation_type.employer','Nila Analytics India Private Limited','Nila Analytics','IN','verification_status.verified'),
('10000000-0000-4000-8000-000000000202','10000000-0000-4000-8000-000000000102','organisation_type.university','Aarohan Institute of Technology','Aarohan Institute','IN','verification_status.verified')
ON CONFLICT(id) DO NOTHING;
INSERT INTO organisation.organisation_membership(tenant_id,organisation_id,user_account_id,organisation_role_key)
VALUES
('10000000-0000-4000-8000-000000000101','10000000-0000-4000-8000-000000000201','10000000-0000-4000-8000-000000000001','organisation_role.admin'),
('10000000-0000-4000-8000-000000000101','10000000-0000-4000-8000-000000000201','10000000-0000-4000-8000-000000000002','organisation_role.recruiter'),
('10000000-0000-4000-8000-000000000102','10000000-0000-4000-8000-000000000202','10000000-0000-4000-8000-000000000005','organisation_role.admin')
ON CONFLICT(organisation_id,user_account_id) DO NOTHING;

INSERT INTO gig.gig_worker_profile(id,user_account_id,public_name,bio,home_country_code)
VALUES('10000000-0000-4000-8000-000000000701','10000000-0000-4000-8000-000000000004','Mira Sen (synthetic)','Presentation designer in Bengaluru specialising in clear hiring and analytics decks.','IN')
ON CONFLICT(id) DO NOTHING;
INSERT INTO billing.subscription_plan(plan_code,plan_name,monthly_price,currency_code,entitlements)
VALUES('BENCH_PLAN','Benchmark Hiring Plan',0,'INR','{"users":100,"devices_per_user":3}'::jsonb)
ON CONFLICT(plan_code) DO NOTHING;
INSERT INTO licensing.licence(id,tenant_id,plan_id,maximum_users,maximum_devices_per_user)
SELECT '10000000-0000-4000-8000-000000000801','10000000-0000-4000-8000-000000000101',id,100,3
FROM billing.subscription_plan WHERE plan_code='BENCH_PLAN' ON CONFLICT(id) DO NOTHING;
INSERT INTO licensing.subscription_period(licence_id,period_start,period_end)
VALUES('10000000-0000-4000-8000-000000000801',now()-interval '1 day',now()+interval '365 days') ON CONFLICT DO NOTHING;
INSERT INTO licensing.seat_allocation(tenant_id,licence_id,user_account_id,allocated_by) VALUES
('10000000-0000-4000-8000-000000000101','10000000-0000-4000-8000-000000000801','10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001'),
('10000000-0000-4000-8000-000000000101','10000000-0000-4000-8000-000000000801','10000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001'),
('10000000-0000-4000-8000-000000000101','10000000-0000-4000-8000-000000000801','10000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001')
ON CONFLICT DO NOTHING;
INSERT INTO billing.wallet(id,tenant_id,owner_organisation_id,currency_code,available_balance)
VALUES('10000000-0000-4000-8000-000000000901','10000000-0000-4000-8000-000000000101','10000000-0000-4000-8000-000000000201','INR',1000000)
ON CONFLICT(id) DO NOTHING;
INSERT INTO billing.wallet_ledger_entry(wallet_id,currency_code,entry_type_key,amount,balance_after,idempotency_key,request_hash,reference_type,reference_id,created_by)
VALUES('10000000-0000-4000-8000-000000000901','INR','wallet_entry_type.credit',1000000,1000000,'benchmark-opening-credit',encode(digest('benchmark-opening-credit-v1','sha256'),'hex'),'benchmark','opening-balance','10000000-0000-4000-8000-000000000001')
ON CONFLICT(wallet_id,idempotency_key) DO NOTHING;
INSERT INTO gig.gig_service_offering(gig_worker_profile_id,category_key,title,description,rate_amount,currency_code,rate_unit_key)
VALUES('10000000-0000-4000-8000-000000000701','gig_service_category.design','Hiring analytics presentation design','Design an accessible presentation for a hiring funnel review.',1500,'INR','gig_rate_unit.hour')
ON CONFLICT DO NOTHING;
COMMIT;
