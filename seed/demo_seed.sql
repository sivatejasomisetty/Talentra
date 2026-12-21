-- Small stakeholder walkthrough dataset. Run on a disposable demo branch after all migrations.
BEGIN;
INSERT INTO identity.user_account(id,email,preferred_language) VALUES
('00000000-0000-4000-8000-000000000001','platform.admin@talentra.demo','en'),
('00000000-0000-4000-8000-000000000002','university.admin@example.invalid','en'),
('00000000-0000-4000-8000-000000000003','tpo@example.invalid','en'),
('00000000-0000-4000-8000-000000000004','employer.admin@example.invalid','en'),
('00000000-0000-4000-8000-000000000005','recruiter@example.invalid','en'),
('00000000-0000-4000-8000-000000000006','consultant@example.invalid','en'),
('00000000-0000-4000-8000-000000000007','candidate@example.invalid','en'),
('00000000-0000-4000-8000-000000000008','gig.worker@example.invalid','en')
ON CONFLICT(id) DO NOTHING;

INSERT INTO security.platform_role_grant(user_account_id,role_definition_id,granted_by)
SELECT '00000000-0000-4000-8000-000000000001',id,'00000000-0000-4000-8000-000000000001'
FROM security.role_definition WHERE role_code='platform_admin'
ON CONFLICT DO NOTHING;

INSERT INTO tenant.tenant(id,tenant_code,tenant_name,tenant_type_key,default_country_code) VALUES
('00000000-0000-4000-8000-000000000101','DEMO-UNI','Demo University','tenant_type.university','IN'),
('00000000-0000-4000-8000-000000000102','DEMO-EMP','Demo Employer','tenant_type.employer','IN')
ON CONFLICT(id) DO NOTHING;
INSERT INTO tenant.tenant_membership(tenant_id,user_account_id) VALUES
('00000000-0000-4000-8000-000000000101','00000000-0000-4000-8000-000000000002'),
('00000000-0000-4000-8000-000000000101','00000000-0000-4000-8000-000000000003'),
('00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000004'),
('00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000005'),
('00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000006')
ON CONFLICT(tenant_id,user_account_id) DO NOTHING;
INSERT INTO tenant.tenant_role_grant(tenant_id,user_account_id,role_definition_id,granted_by)
SELECT x.tenant_id,x.user_id,r.id,x.granted_by FROM (VALUES
('00000000-0000-4000-8000-000000000101'::uuid,'00000000-0000-4000-8000-000000000002'::uuid,'00000000-0000-4000-8000-000000000002'::uuid,'tenant_admin'),
('00000000-0000-4000-8000-000000000101'::uuid,'00000000-0000-4000-8000-000000000003'::uuid,'00000000-0000-4000-8000-000000000002'::uuid,'placement_officer'),
('00000000-0000-4000-8000-000000000102'::uuid,'00000000-0000-4000-8000-000000000004'::uuid,'00000000-0000-4000-8000-000000000004'::uuid,'tenant_admin'),
('00000000-0000-4000-8000-000000000102'::uuid,'00000000-0000-4000-8000-000000000004'::uuid,'00000000-0000-4000-8000-000000000004'::uuid,'employer_admin'),
('00000000-0000-4000-8000-000000000102'::uuid,'00000000-0000-4000-8000-000000000005'::uuid,'00000000-0000-4000-8000-000000000004'::uuid,'recruiter'),
('00000000-0000-4000-8000-000000000102'::uuid,'00000000-0000-4000-8000-000000000006'::uuid,'00000000-0000-4000-8000-000000000004'::uuid,'consultant')
) x(tenant_id,user_id,granted_by,role_code) JOIN security.role_definition r ON r.role_code=x.role_code
ON CONFLICT DO NOTHING;

INSERT INTO organisation.organisation(id,tenant_id,organisation_type_key,legal_name,display_name,registration_country_code,verification_status_key) VALUES
('00000000-0000-4000-8000-000000000201','00000000-0000-4000-8000-000000000101','organisation_type.university','Demo University Trust','Demo University','IN','verification_status.verified'),
('00000000-0000-4000-8000-000000000202','00000000-0000-4000-8000-000000000102','organisation_type.employer','Talent Systems India Pvt Ltd','Talent Systems','IN','verification_status.verified')
ON CONFLICT(id) DO NOTHING;
INSERT INTO organisation.organisation_membership(tenant_id,organisation_id,user_account_id,organisation_role_key)
VALUES
('00000000-0000-4000-8000-000000000101','00000000-0000-4000-8000-000000000201','00000000-0000-4000-8000-000000000002','organisation_role.admin'),
('00000000-0000-4000-8000-000000000101','00000000-0000-4000-8000-000000000201','00000000-0000-4000-8000-000000000003','organisation_role.admin'),
('00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000202','00000000-0000-4000-8000-000000000004','organisation_role.admin'),
('00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000202','00000000-0000-4000-8000-000000000005','organisation_role.recruiter')
ON CONFLICT(organisation_id,user_account_id) DO NOTHING;
INSERT INTO organisation.organisation_location(organisation_id,location_name,city_name,country_code,is_primary)
VALUES('00000000-0000-4000-8000-000000000202','Head Office','Bengaluru','IN',true)
ON CONFLICT DO NOTHING;
INSERT INTO organisation.organisation_identifier(organisation_id,country_code,identifier_type_code,identifier_value_token,verification_status_key)
VALUES('00000000-0000-4000-8000-000000000202','IN','GSTIN_TOKEN','demo-gstin-token-not-real','verification_status.verified')
ON CONFLICT(country_code,identifier_type_code,identifier_value_token) DO NOTHING;

INSERT INTO profile.candidate_profile(id,user_account_id,full_name,headline,summary,current_country_code,current_city_name,total_experience_months,profile_visibility_key)
VALUES('00000000-0000-4000-8000-000000000301','00000000-0000-4000-8000-000000000007','Aarav Kumar','Computer Science Graduate | Python | SQL','Final-year student interested in backend engineering and data systems.','IN','Tirupati',0,'profile_visibility.discoverable')
ON CONFLICT(id) DO NOTHING;
INSERT INTO profile.candidate_contact(candidate_profile_id,contact_type_key,contact_value,is_primary,is_verified,visibility_key)
VALUES('00000000-0000-4000-8000-000000000301','contact_type.email','candidate@talentra.demo',true,true,'visibility.granted')
ON CONFLICT DO NOTHING;
INSERT INTO profile.candidate_education(candidate_profile_id,institution_name,qualification_key,field_of_study,start_month,end_month,country_code)
VALUES('00000000-0000-4000-8000-000000000301','Demo Institute','qualification.bachelors','Computer Science',DATE '2023-08-01',NULL,'IN')
ON CONFLICT DO NOTHING;
INSERT INTO profile.candidate_skill(candidate_profile_id,skill_id,proficiency_key,years_experience,is_primary)
SELECT '00000000-0000-4000-8000-000000000301',id,'proficiency.working',1.0,skill_code='python'
FROM master.skill WHERE skill_code IN ('python','sql','postgresql') ON CONFLICT DO NOTHING;
INSERT INTO profile.candidate_language(candidate_profile_id,language_code,proficiency_key)
VALUES('00000000-0000-4000-8000-000000000301','en','proficiency.advanced'),('00000000-0000-4000-8000-000000000301','te','proficiency.advanced')
ON CONFLICT(candidate_profile_id,language_code) DO NOTHING;
INSERT INTO profile.candidate_tenant_affiliation(tenant_id,candidate_profile_id,affiliation_type_key,external_student_or_member_ref)
VALUES('00000000-0000-4000-8000-000000000101','00000000-0000-4000-8000-000000000301','affiliation_type.student','DEMO-STU-001')
ON CONFLICT(tenant_id,candidate_profile_id,affiliation_type_key) DO NOTHING;
INSERT INTO profile.candidate_access_grant(candidate_profile_id,tenant_id,purpose_key,granted_by)
VALUES('00000000-0000-4000-8000-000000000301','00000000-0000-4000-8000-000000000101','grant_purpose.placement_support','00000000-0000-4000-8000-000000000007')
ON CONFLICT DO NOTHING;

INSERT INTO recruitment.job_requirement(id,tenant_id,organisation_id,public_id,title,description,job_category_key,employment_type_key,work_arrangement_key,job_status_key,seniority_key,country_code,city_name,positions_available,minimum_experience_months,salary_min,salary_max,salary_currency_code,salary_period_key,open_to_consultants,published_at,application_deadline,created_by)
VALUES('00000000-0000-4000-8000-000000000401','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000202','DEMO-SWE-001','Graduate Software Engineer','Build backend services, APIs, database workflows, and automated tests.','job_category.permanent','employment_type.permanent','work_arrangement.hybrid','job_status.published','seniority.entry','IN','Bengaluru',3,0,500000,800000,'INR','salary_period.year',true,now(),now()+interval '30 days','00000000-0000-4000-8000-000000000004')
ON CONFLICT(id) DO NOTHING;
INSERT INTO recruitment.job_skill(job_requirement_id,skill_id,is_required,minimum_years)
SELECT '00000000-0000-4000-8000-000000000401',id,true,0 FROM master.skill WHERE skill_code IN ('python','sql','postgresql') ON CONFLICT DO NOTHING;
INSERT INTO recruitment.job_team_member(tenant_id,job_requirement_id,user_account_id,member_role_key,assigned_by)
VALUES('00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000401','00000000-0000-4000-8000-000000000005','job_member_role.recruiter','00000000-0000-4000-8000-000000000004')
ON CONFLICT DO NOTHING;
INSERT INTO recruitment.application(id,tenant_id,job_requirement_id,candidate_profile_id,application_status_key,application_source_key,created_by,updated_by)
VALUES('00000000-0000-4000-8000-000000000501','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000401','00000000-0000-4000-8000-000000000301','application_status.applied','application_source.campus','00000000-0000-4000-8000-000000000007','00000000-0000-4000-8000-000000000007')
ON CONFLICT(id) DO NOTHING;
INSERT INTO recruitment.application_visibility_grant(application_id,tenant_id,purpose_key,granted_by)
VALUES('00000000-0000-4000-8000-000000000501','00000000-0000-4000-8000-000000000101','grant_purpose.placement_support','00000000-0000-4000-8000-000000000007')
ON CONFLICT DO NOTHING;

INSERT INTO sourcing.sourcing_request(id,tenant_id,job_requirement_id,requester_user_id,brief,target_count,due_at)
VALUES('00000000-0000-4000-8000-000000000601','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000401','00000000-0000-4000-8000-000000000004','Find two additional entry-level backend candidates.',2,now()+interval '14 days')
ON CONFLICT(id) DO NOTHING;
INSERT INTO sourcing.consultant_engagement(id,tenant_id,sourcing_request_id,consultant_user_id,engagement_status_key,responded_at,accepted_at)
VALUES('00000000-0000-4000-8000-000000000602','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000601','00000000-0000-4000-8000-000000000006','engagement_status.accepted',now(),now())
ON CONFLICT(id) DO NOTHING;

INSERT INTO gig.gig_worker_profile(id,user_account_id,public_name,bio,home_country_code)
VALUES('00000000-0000-4000-8000-000000000701','00000000-0000-4000-8000-000000000008','Riya Designer','Independent design and presentation specialist.','IN')
ON CONFLICT(id) DO NOTHING;
INSERT INTO gig.gig_service_offering(gig_worker_profile_id,category_key,title,description,rate_amount,currency_code,rate_unit_key)
VALUES('00000000-0000-4000-8000-000000000701','gig_service_category.design','Presentation design','Create clean pitch decks and reports.',1200,'INR','gig_rate_unit.fixed')
ON CONFLICT DO NOTHING;
INSERT INTO gig.gig_request(id,tenant_id,requester_organisation_id,public_id,title,description,service_category_key,start_at,end_at,capacity,pricing_type_key,price_amount,currency_code)
VALUES('00000000-0000-4000-8000-000000000702','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000202','DEMO-GIG-001','Design a hiring dashboard deck','Create a 10-slide dashboard concept deck.', 'gig_service_category.design',now()+interval '10 days',now()+interval '12 days',2,'gig_pricing_type.fixed',8000,'INR')
ON CONFLICT(id) DO NOTHING;
INSERT INTO gig.gig_application(id,tenant_id,gig_request_id,gig_worker_profile_id,cover_note)
VALUES('00000000-0000-4000-8000-000000000703','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000702','00000000-0000-4000-8000-000000000701','I can deliver the first draft within two days.')
ON CONFLICT(id) DO NOTHING;

INSERT INTO billing.subscription_plan(plan_code,plan_name,monthly_price,currency_code,entitlements)
VALUES('DEMO_TEAM','Demo Team Plan',4999,'INR','{"users":10,"devices_per_user":2,"profile_downloads":100}'::jsonb)
ON CONFLICT(plan_code) DO NOTHING;
INSERT INTO licensing.licence(id,tenant_id,plan_id,maximum_users,maximum_devices_per_user)
SELECT '00000000-0000-4000-8000-000000000801','00000000-0000-4000-8000-000000000102',id,10,2 FROM billing.subscription_plan WHERE plan_code='DEMO_TEAM'
ON CONFLICT(id) DO NOTHING;
INSERT INTO licensing.subscription_period(licence_id,period_start,period_end)
VALUES('00000000-0000-4000-8000-000000000801',now()-interval '1 day',now()+interval '30 days')
ON CONFLICT DO NOTHING;
INSERT INTO licensing.seat_allocation(tenant_id,licence_id,user_account_id,allocated_by)
VALUES
('00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000801','00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000004'),
('00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000801','00000000-0000-4000-8000-000000000005','00000000-0000-4000-8000-000000000004'),
('00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000801','00000000-0000-4000-8000-000000000006','00000000-0000-4000-8000-000000000004')
ON CONFLICT DO NOTHING;
INSERT INTO billing.wallet(id,tenant_id,owner_organisation_id,currency_code,available_balance)
VALUES('00000000-0000-4000-8000-000000000901','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000202','INR',0)
ON CONFLICT(id) DO NOTHING;
WITH inserted AS (
 INSERT INTO billing.wallet_ledger_entry(wallet_id,entry_type_key,amount,balance_after,idempotency_key,request_hash,reference_type,reference_id,created_by)
 VALUES('00000000-0000-4000-8000-000000000901','wallet_entry_type.credit',5000,5000,'demo-opening-credit',encode(digest('demo-opening-credit','sha256'),'hex'),'demo','opening-balance','00000000-0000-4000-8000-000000000004')
 ON CONFLICT(wallet_id,idempotency_key) DO NOTHING RETURNING wallet_id
)
UPDATE billing.wallet w SET available_balance=5000,updated_at=now() FROM inserted i WHERE w.id=i.wallet_id;
INSERT INTO security.audit_event(actor_user_id,tenant_id,action_code,resource_type,resource_id,metadata)
VALUES('00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000102','demo.seed.created','tenant','00000000-0000-4000-8000-000000000102','{"seed":"demo_seed.sql"}'::jsonb);
COMMIT;
