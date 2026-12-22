-- Add explicit university visibility for a representative synthetic application subset.
INSERT INTO recruitment.application_visibility_grant(
    application_id, tenant_id, purpose_key, granted_by
)
SELECT md5('talentra-scale-application-' || g)::uuid,
       '10000000-0000-4000-8000-000000000102'::uuid,
       'grant_purpose.placement_support',
       '10000000-0000-4000-8000-000000000005'::uuid
FROM generate_series(1, LEAST(:'application_count'::bigint, 1000)) AS g
ON CONFLICT DO NOTHING;

ANALYZE recruitment.application;
ANALYZE recruitment.application_status_event;
