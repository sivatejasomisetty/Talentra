SELECT 'identity.user_account' AS table_name,count(*) AS row_count FROM identity.user_account
UNION ALL SELECT 'profile.candidate_profile',count(*) FROM profile.candidate_profile
UNION ALL SELECT 'recruitment.job_requirement',count(*) FROM recruitment.job_requirement
UNION ALL SELECT 'recruitment.application',count(*) FROM recruitment.application
UNION ALL SELECT 'recruitment.application_status_event',count(*) FROM recruitment.application_status_event
UNION ALL SELECT 'profile.candidate_access_grant',count(*) FROM profile.candidate_access_grant
UNION ALL SELECT 'gig.gig_request',count(*) FROM gig.gig_request
UNION ALL SELECT 'gig.gig_assignment',count(*) FROM gig.gig_assignment
UNION ALL SELECT 'billing.wallet_ledger_entry',count(*) FROM billing.wallet_ledger_entry
UNION ALL SELECT 'scale.identity.user_account',count(*) FROM identity.user_account
 WHERE email LIKE 'candidate+%@synthetic.talentra.invalid'
UNION ALL SELECT 'scale.profile.candidate_profile',count(*) FROM profile.candidate_profile cp
 JOIN identity.user_account ua ON ua.id=cp.user_account_id
 WHERE ua.email LIKE 'candidate+%@synthetic.talentra.invalid'
UNION ALL SELECT 'scale.recruitment.job_requirement',count(*) FROM recruitment.job_requirement
 WHERE public_id LIKE 'SCALE-JOB-%'
UNION ALL SELECT 'scale.recruitment.application',count(*) FROM recruitment.application a
 JOIN recruitment.job_requirement j ON j.id=a.job_requirement_id AND j.tenant_id=a.tenant_id
 WHERE j.public_id LIKE 'SCALE-JOB-%'
UNION ALL SELECT 'scale.recruitment.application_status_event',count(*)
 FROM recruitment.application_status_event e
 JOIN recruitment.application a ON a.id=e.application_id
 JOIN recruitment.job_requirement j ON j.id=a.job_requirement_id AND j.tenant_id=a.tenant_id
 WHERE j.public_id LIKE 'SCALE-JOB-%'
ORDER BY table_name;
