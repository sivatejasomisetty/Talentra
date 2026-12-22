-- Run as the maintenance owner after demo_seed and app provisioning on a disposable database.
BEGIN ISOLATION LEVEL REPEATABLE READ;
DO $$
DECLARE
    employer uuid := '00000000-0000-4000-8000-000000000102';
    other_tenant uuid;
    expected bigint;
    actual bigint;
    other_before bigint;
BEGIN
    SELECT id INTO STRICT other_tenant FROM tenant.tenant WHERE id<>employer ORDER BY id LIMIT 1;
    SELECT count(*) INTO other_before FROM analytics.fact_application WHERE tenant_id=other_tenant;
    SELECT count(*) INTO expected FROM recruitment.application a JOIN recruitment.job_requirement j
      ON (j.id,j.tenant_id)=(a.job_requirement_id,a.tenant_id)
      WHERE a.tenant_id=employer AND j.deleted_at IS NULL;
    IF expected=0 THEN RAISE EXCEPTION 'Missing demo applications'; END IF;
    actual := analytics.refresh_application_mart(employer);
    IF actual<>expected OR actual<>(SELECT sum(applications) FROM analytics.agg_job_source_day WHERE tenant_id=employer)
      THEN RAISE EXCEPTION 'Fact totals differ'; END IF;
    IF other_before<>(SELECT count(*) FROM analytics.fact_application WHERE tenant_id=other_tenant)
      THEN RAISE EXCEPTION 'Other tenant changed'; END IF;
    BEGIN
        PERFORM analytics.refresh_application_mart(employer);
        RAISE EXCEPTION 'Duplicate transaction accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM<>'Use a newer transaction for refresh' THEN RAISE; END IF;
    END;
    BEGIN
        INSERT INTO analytics.fact_application
        SELECT other_tenant,gen_random_uuid(),job_key,submitted_day,source_key,status_key
        FROM analytics.fact_application WHERE tenant_id=employer LIMIT 1;
        RAISE EXCEPTION 'Cross-tenant job accepted';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    IF has_function_privilege('talentra_app','analytics.refresh_application_mart(uuid)','EXECUTE')
        OR has_table_privilege('talentra_app','analytics.fact_application','SELECT')
        OR has_table_privilege('talentra_app','analytics.agg_job_source_day','SELECT')
      THEN RAISE EXCEPTION 'Runtime access to private reporting data'; END IF;
END $$;
ROLLBACK;
