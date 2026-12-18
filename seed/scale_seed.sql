-- Large synthetic performance seed. psql only; run on an isolated, adequately sized benchmark DB.
-- Defaults match the docket targets. Override with: psql ... -v candidate_count=10000 -v job_count=1000 -v application_count=50000 -f scale_seed.sql
\if :{?candidate_count}
\else
\set candidate_count 1000000
\endif
\if :{?job_count}
\else
\set job_count 100000
\endif
\if :{?application_count}
\else
\set application_count 5000000
\endif
\echo Seeding candidates=:candidate_count jobs=:job_count applications=:application_count
SET synchronous_commit=off;
SET maintenance_work_mem='256MB';

-- Candidate identity and canonical profiles. Deliberately repeated names and multilingual samples test data quality/search.
INSERT INTO identity.user_account(id,email,preferred_language)
SELECT md5('talentra-scale-user-'||g)::uuid,
       'candidate+'||g||'@synthetic.talentra.invalid',
       CASE g%6 WHEN 0 THEN 'te' WHEN 1 THEN 'hi' WHEN 2 THEN 'ta' WHEN 3 THEN 'kn' WHEN 4 THEN 'en' ELSE 'bn' END
FROM generate_series(1, :'candidate_count'::bigint) AS g
ON CONFLICT(id) DO NOTHING;
INSERT INTO profile.candidate_profile(id,user_account_id,full_name,headline,summary,current_country_code,current_city_name,total_experience_months,profile_visibility_key,preferred_language)
SELECT md5('talentra-scale-profile-'||g)::uuid,
       md5('talentra-scale-user-'||g)::uuid,
       CASE g%8
        WHEN 0 THEN 'కిరణ్ కుమార్ '||((g%20000)+1)
        WHEN 1 THEN 'आरव शर्मा '||((g%20000)+1)
        WHEN 2 THEN 'Arjun Kumar '||((g%20000)+1)
        WHEN 3 THEN 'Priya Reddy '||((g%20000)+1)
        WHEN 4 THEN 'Ananya Iyer '||((g%20000)+1)
        WHEN 5 THEN 'Mohammed Ali '||((g%20000)+1)
        WHEN 6 THEN 'Sanjay Patel '||((g%20000)+1)
        ELSE 'Candidate '||((g%20000)+1) END,
       CASE g%4 WHEN 0 THEN 'Graduate software engineer' WHEN 1 THEN 'Data analyst' WHEN 2 THEN 'Frontend developer' ELSE 'Operations associate' END,
       'Synthetic profile for Talentra benchmark; candidate sequence '||g,
       'IN', CASE g%6 WHEN 0 THEN 'Tirupati' WHEN 1 THEN 'Hyderabad' WHEN 2 THEN 'Bengaluru' WHEN 3 THEN 'Chennai' WHEN 4 THEN 'Pune' ELSE 'Delhi' END,
       (g%121), 'profile_visibility.discoverable',
       CASE g%6 WHEN 0 THEN 'te' WHEN 1 THEN 'hi' WHEN 2 THEN 'ta' WHEN 3 THEN 'kn' WHEN 4 THEN 'en' ELSE 'bn' END
FROM generate_series(1, :'candidate_count'::bigint) AS g
ON CONFLICT(id) DO NOTHING;

-- Benchmark jobs share one employer organisation, while every row remains tenant-keyed.
INSERT INTO recruitment.job_requirement(id,tenant_id,organisation_id,public_id,title,description,job_category_key,employment_type_key,work_arrangement_key,job_status_key,seniority_key,country_code,city_name,positions_available,minimum_experience_months,maximum_experience_months,open_to_consultants,published_at,application_deadline,created_by)
SELECT md5('talentra-scale-job-'||g)::uuid,
       '10000000-0000-4000-8000-000000000101'::uuid,
       '10000000-0000-4000-8000-000000000201'::uuid,
       'SCALE-JOB-'||lpad(g::text,7,'0'),
       CASE g%5 WHEN 0 THEN 'Graduate Software Engineer' WHEN 1 THEN 'Data Analyst' WHEN 2 THEN 'Frontend Engineer' WHEN 3 THEN 'Cloud Support Associate' ELSE 'Operations Specialist' END,
       'Synthetic job requirement '||g||' for search and application query benchmarking.',
       CASE g%4 WHEN 0 THEN 'job_category.professional_staffing' WHEN 1 THEN 'job_category.permanent' WHEN 2 THEN 'job_category.campus_fresher' ELSE 'job_category.general_staffing' END,
       CASE g%4 WHEN 0 THEN 'employment_type.contract' WHEN 1 THEN 'employment_type.permanent' WHEN 2 THEN 'employment_type.internship' ELSE 'employment_type.temporary' END,
       CASE g%3 WHEN 0 THEN 'work_arrangement.remote' WHEN 1 THEN 'work_arrangement.hybrid' ELSE 'work_arrangement.onsite' END,
       'job_status.published',
       CASE g%4 WHEN 0 THEN 'seniority.entry' WHEN 1 THEN 'seniority.junior' WHEN 2 THEN 'seniority.mid' ELSE 'seniority.senior' END,
       'IN', CASE g%5 WHEN 0 THEN 'Bengaluru' WHEN 1 THEN 'Hyderabad' WHEN 2 THEN 'Chennai' WHEN 3 THEN 'Pune' ELSE 'Remote' END,
       1+(g%5), (g%48)*3, (g%48)*3+36, (g%3=0), now()-((g%90)::text||' days')::interval, now()+interval '30 days',
       '10000000-0000-4000-8000-000000000001'::uuid
FROM generate_series(1, :'job_count'::bigint) AS g
ON CONFLICT(id) DO NOTHING;

INSERT INTO recruitment.job_team_member(tenant_id,job_requirement_id,user_account_id,member_role_key,assigned_by)
SELECT '10000000-0000-4000-8000-000000000101'::uuid,md5('talentra-scale-job-'||g)::uuid,
       '10000000-0000-4000-8000-000000000002'::uuid,'job_member_role.recruiter',
       '10000000-0000-4000-8000-000000000001'::uuid
FROM generate_series(1, :'job_count'::bigint) AS g
ON CONFLICT DO NOTHING;

-- Five unique job applications per candidate by default. Deterministic mapping avoids duplicate active candidate/job pairs.
INSERT INTO recruitment.application(id,tenant_id,job_requirement_id,candidate_profile_id,attempt_number,application_status_key,application_source_key,submitted_at,created_by,updated_by)
SELECT md5('talentra-scale-application-'||n)::uuid,
       '10000000-0000-4000-8000-000000000101'::uuid,
       md5('talentra-scale-job-'||((((((n-1)/GREATEST(:'candidate_count'::bigint,1))*7919)+(((n-1)%GREATEST(:'candidate_count'::bigint,1))+1)*31)%GREATEST(:'job_count'::bigint,1))+1))::uuid,
       md5('talentra-scale-profile-'||(((n-1)%GREATEST(:'candidate_count'::bigint,1))+1))::uuid,
       1,
       CASE n%100 WHEN 0 THEN 'application_status.joined' WHEN 1 THEN 'application_status.rejected' WHEN 2 THEN 'application_status.withdrawn'
        WHEN 3 THEN 'application_status.offered' WHEN 4 THEN 'application_status.interview' WHEN 5 THEN 'application_status.shortlisted'
        WHEN 6 THEN 'application_status.screening' ELSE 'application_status.applied' END,
       CASE n%5 WHEN 0 THEN 'application_source.campus' WHEN 1 THEN 'application_source.direct' WHEN 2 THEN 'application_source.referral' WHEN 3 THEN 'application_source.recruiter' ELSE 'application_source.consultant' END,
       now()-((n%365)::text||' days')::interval,
       '10000000-0000-4000-8000-000000000001'::uuid,
       '10000000-0000-4000-8000-000000000001'::uuid
FROM generate_series(1, :'application_count'::bigint) AS n
ON CONFLICT(id) DO NOTHING;


-- University affiliation/consent projections for a representative subset of applications.
INSERT INTO profile.candidate_tenant_affiliation(tenant_id,candidate_profile_id,affiliation_type_key,external_student_or_member_ref)
SELECT '10000000-0000-4000-8000-000000000102'::uuid,md5('talentra-scale-profile-'||g)::uuid,'affiliation_type.student','BENCH-STU-'||g
FROM generate_series(1,LEAST(:'candidate_count'::bigint,1000)) AS g ON CONFLICT DO NOTHING;
INSERT INTO profile.candidate_access_grant(candidate_profile_id,tenant_id,purpose_key,granted_by)
SELECT md5('talentra-scale-profile-'||g)::uuid,'10000000-0000-4000-8000-000000000102'::uuid,'grant_purpose.placement_support','10000000-0000-4000-8000-000000000005'::uuid
FROM generate_series(1,LEAST(:'candidate_count'::bigint,1000)) AS g ON CONFLICT DO NOTHING;
INSERT INTO recruitment.application_visibility_grant(application_id,tenant_id,purpose_key,granted_by)
SELECT md5('talentra-scale-application-'||g)::uuid,'10000000-0000-4000-8000-000000000102'::uuid,
       'grant_purpose.placement_support','10000000-0000-4000-8000-000000000005'::uuid
FROM generate_series(1,LEAST(:'application_count'::bigint,1000)) AS g ON CONFLICT DO NOTHING;

-- Consultant sourcing rows are restricted to jobs explicitly open to consultants.
INSERT INTO sourcing.sourcing_request(id,tenant_id,job_requirement_id,requester_user_id,brief,target_count,due_at)
SELECT md5('talentra-scale-sourcing-'||g)::uuid,'10000000-0000-4000-8000-000000000101'::uuid,
       md5('talentra-scale-job-'||(g*3))::uuid,'10000000-0000-4000-8000-000000000001'::uuid,
       'Synthetic consultant sourcing brief '||g,1,now()+interval '14 days'
FROM generate_series(1,LEAST((:'job_count'::bigint/3),1000)) AS g ON CONFLICT(id) DO NOTHING;
INSERT INTO sourcing.consultant_engagement(id,tenant_id,sourcing_request_id,consultant_user_id,engagement_status_key,responded_at,accepted_at)
SELECT md5('talentra-scale-engagement-'||g)::uuid,'10000000-0000-4000-8000-000000000101'::uuid,
       md5('talentra-scale-sourcing-'||g)::uuid,'10000000-0000-4000-8000-000000000003'::uuid,
       'engagement_status.accepted',now(),now()
FROM generate_series(1,LEAST((:'job_count'::bigint/3),1000)) AS g ON CONFLICT(id) DO NOTHING;
INSERT INTO sourcing.sourced_candidate(id,tenant_id,consultant_engagement_id,candidate_profile_id,sourced_candidate_status_key,created_by)
SELECT md5('talentra-scale-sourced-candidate-'||g)::uuid,'10000000-0000-4000-8000-000000000101'::uuid,
       md5('talentra-scale-engagement-'||g)::uuid,md5('talentra-scale-profile-'||g)::uuid,
       'sourced_candidate_status.submitted','10000000-0000-4000-8000-000000000003'::uuid
FROM generate_series(1,LEAST((:'job_count'::bigint/3),:'candidate_count'::bigint,1000)) AS g ON CONFLICT(id) DO NOTHING;

-- Gig, integration and notification rows make the module queries non-empty without affecting the core scale ratios.
INSERT INTO gig.gig_request(id,tenant_id,requester_organisation_id,public_id,title,description,service_category_key,request_status_key,
 start_at,end_at,capacity,pricing_type_key,price_amount,currency_code)
SELECT md5('talentra-scale-gig-'||g)::uuid,'10000000-0000-4000-8000-000000000101'::uuid,
       '10000000-0000-4000-8000-000000000201'::uuid,'SCALE-GIG-'||lpad(g::text,6,'0'),
       'Synthetic gig request '||g,'Benchmark gig marketplace request.','gig_service_category.design','gig_request_status.open',
       now()+((g%90+10)::text||' days')::interval,now()+((g%90+11)::text||' days')::interval,
       1+(g%4),'gig_pricing_type.fixed',1000+(g%9000),'INR'
FROM generate_series(1,1000) AS g ON CONFLICT(id) DO NOTHING;
INSERT INTO integration.outbox_event(aggregate_type,aggregate_id,event_type,idempotency_key,payload,outbox_status_key,available_at)
SELECT 'application',md5('talentra-scale-application-'||g),'application.submitted','bench-outbox-'||g,
       jsonb_build_object('synthetic',true,'sequence',g),CASE WHEN g%10=0 THEN 'outbox_status.retry' ELSE 'outbox_status.pending' END,now()
FROM generate_series(1,1000) AS g ON CONFLICT(idempotency_key) DO NOTHING;
INSERT INTO communication.notification_delivery(user_account_id,notification_type_key,channel_key,delivery_status_key,template_key,payload_metadata)
SELECT md5('talentra-scale-user-'||g)::uuid,'notification_type.application_update','notification_channel.in_app',
       'notification_delivery_status.queued','application-update',jsonb_build_object('synthetic',true,'sequence',g)
FROM generate_series(1,LEAST(:'candidate_count'::bigint,1000)) AS g;
INSERT INTO recruitment.profile_access_event(candidate_profile_id,actor_user_id,tenant_id,access_type_key,purpose_key,occurred_at)
SELECT md5('talentra-scale-profile-'||g)::uuid,'10000000-0000-4000-8000-000000000002'::uuid,
       '10000000-0000-4000-8000-000000000101'::uuid,'profile_access_type.view','grant_purpose.job_application',now()-((g%30)::text||' days')::interval
FROM generate_series(1,LEAST(:'candidate_count'::bigint,1000)) AS g;

ANALYZE identity.user_account;
ANALYZE profile.candidate_profile;
ANALYZE recruitment.job_requirement;
ANALYZE recruitment.application;
ANALYZE recruitment.application_status_event;
ANALYZE profile.candidate_access_grant;
RESET synchronous_commit;
\echo Scale seed complete. Review counts with benchmarks/row_counts.sql
