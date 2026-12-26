-- Q05 alternative for a recruiter assigned most of the synthetic job inventory.
-- Preaggregate application counts before carrying job titles through the join.
-- uq_job_team_member_active guarantees at most one live membership per job/user.
WITH volumes AS MATERIALIZED (
    SELECT tenant_id, job_requirement_id, count(*) AS applications
    FROM recruitment.application
    GROUP BY tenant_id, job_requirement_id
)
SELECT j.id, j.title, coalesce(v.applications,0) AS applications
FROM recruitment.job_team_member tm
JOIN recruitment.job_requirement j ON (j.id,j.tenant_id)=(tm.job_requirement_id,tm.tenant_id)
LEFT JOIN volumes v ON (v.job_requirement_id,v.tenant_id)=(j.id,j.tenant_id)
WHERE tm.user_account_id='10000000-0000-4000-8000-000000000002'::uuid
  AND tm.revoked_at IS NULL
ORDER BY applications DESC LIMIT 50;
