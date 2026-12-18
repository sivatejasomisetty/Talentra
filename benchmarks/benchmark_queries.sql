-- Run each query 5-10 times after warm-up. Save EXPLAIN ANALYZE output and report p50/p95/p99.
-- Q01: Published job search by location/category, ordered by recency.
EXPLAIN (ANALYZE,BUFFERS) SELECT id,public_id,title,city_name,published_at
FROM recruitment.job_requirement WHERE job_status_key='job_status.published'
 AND country_code='IN' AND city_name='Bengaluru' AND job_category_key='job_category.permanent'
ORDER BY published_at DESC LIMIT 50;

-- Q02: Candidate search using full-text profile index.
EXPLAIN (ANALYZE,BUFFERS) SELECT id,full_name,headline FROM profile.candidate_profile
WHERE to_tsvector('simple',coalesce(full_name,'')||' '||coalesce(headline,'')) @@ plainto_tsquery('simple','software engineer')
ORDER BY updated_at DESC LIMIT 100;

-- Q03: Candidate application history.
EXPLAIN (ANALYZE,BUFFERS) SELECT a.id,a.application_status_key,a.submitted_at,j.public_id,j.title
FROM recruitment.application a JOIN recruitment.job_requirement j ON j.id=a.job_requirement_id
WHERE a.candidate_profile_id=(SELECT id FROM profile.candidate_profile ORDER BY created_at LIMIT 1)
ORDER BY a.submitted_at DESC LIMIT 30;

-- Q04: Employer pipeline counts by status for one job.
EXPLAIN (ANALYZE,BUFFERS) SELECT application_status_key,count(*)
FROM recruitment.application WHERE job_requirement_id=(SELECT id FROM recruitment.job_requirement ORDER BY created_at LIMIT 1)
GROUP BY application_status_key;

-- Q05: Recruiter's explicitly assigned jobs and application counts.
EXPLAIN (ANALYZE,BUFFERS) SELECT j.id,j.title,count(a.id) AS applications
FROM recruitment.job_team_member tm JOIN recruitment.job_requirement j ON j.id=tm.job_requirement_id
LEFT JOIN recruitment.application a ON a.job_requirement_id=j.id
WHERE tm.user_account_id='10000000-0000-4000-8000-000000000002'::uuid AND tm.revoked_at IS NULL
GROUP BY j.id,j.title ORDER BY applications DESC LIMIT 50;

-- Q06: University placement view through explicitly granted application visibility.
EXPLAIN (ANALYZE,BUFFERS) SELECT vg.tenant_id,a.application_status_key,count(*)
FROM recruitment.application_visibility_grant vg JOIN recruitment.application a ON a.id=vg.application_id
WHERE vg.revoked_at IS NULL AND (vg.expires_at IS NULL OR vg.expires_at>now())
GROUP BY vg.tenant_id,a.application_status_key;

-- Q07: Consultant's accepted engagements and submitted candidates.
EXPLAIN (ANALYZE,BUFFERS) SELECT e.consultant_user_id,e.id,count(sc.id)
FROM sourcing.consultant_engagement e LEFT JOIN sourcing.sourced_candidate sc ON sc.consultant_engagement_id=e.id
WHERE e.engagement_status_key='engagement_status.accepted' AND e.accepted_at IS NOT NULL
GROUP BY e.consultant_user_id,e.id;

-- Q08: Gig requests with remaining capacity.
EXPLAIN (ANALYZE,BUFFERS) SELECT id,title,capacity,accepted_count,(capacity-accepted_count) AS remaining
FROM gig.gig_request WHERE request_status_key='gig_request_status.open' AND start_at>now()
ORDER BY start_at LIMIT 100;

-- Q09: Wallet's latest ledger entries (tenant filter must also be enforced by RLS).
EXPLAIN (ANALYZE,BUFFERS) SELECT id,entry_type_key,amount,balance_after,created_at
FROM billing.wallet_ledger_entry WHERE wallet_id=(SELECT id FROM billing.wallet ORDER BY created_at LIMIT 1)
ORDER BY created_at DESC LIMIT 50;

-- Q10: Outbox worker polling query. Use SKIP LOCKED in the worker transaction, not in dashboard reads.
EXPLAIN (ANALYZE,BUFFERS) SELECT id,aggregate_type,aggregate_id,event_type,payload
FROM integration.outbox_event WHERE outbox_status_key IN ('outbox_status.pending','outbox_status.retry')
 AND available_at<=now() ORDER BY available_at,id LIMIT 100;

-- Q11: Duplicate-name data-quality investigation (names deliberately repeat in the synthetic dataset).
EXPLAIN (ANALYZE,BUFFERS) SELECT lower(full_name) AS normalized_name,count(*) AS duplicates
FROM profile.candidate_profile GROUP BY lower(full_name) HAVING count(*)>1
ORDER BY duplicates DESC LIMIT 100;

-- Q12: Candidate profile accesses over recent history.
EXPLAIN (ANALYZE,BUFFERS) SELECT tenant_id,access_type_key,count(*)
FROM recruitment.profile_access_event WHERE occurred_at>=now()-interval '30 days'
GROUP BY tenant_id,access_type_key ORDER BY count(*) DESC;
