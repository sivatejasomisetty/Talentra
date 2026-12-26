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
    IF NOT EXISTS (SELECT FROM analytics.mart_refresh
        WHERE tenant_id=employer AND snapshot_at=transaction_timestamp()
          AND application_count=expected)
      THEN RAISE EXCEPTION 'Refresh watermark or count mismatch'; END IF;
    -- Equal totals can hide the wrong job, UTC date, attribution or status.
    IF EXISTS (
        SELECT FROM recruitment.application a
        JOIN recruitment.job_requirement j ON (j.tenant_id,j.id)=(a.tenant_id,a.job_requirement_id)
        LEFT JOIN analytics.fact_application f ON (f.tenant_id,f.application_id)=(a.tenant_id,a.id)
        LEFT JOIN analytics.dim_job_version d ON (d.tenant_id,d.job_key)=(f.tenant_id,f.job_key)
        WHERE a.tenant_id=employer AND j.deleted_at IS NULL AND (
            f.application_id IS NULL OR d.observed_until IS NOT NULL OR
            (d.job_id,d.category_key,d.employment_key,d.city,f.submitted_day,f.source_key,f.status_key)
            IS DISTINCT FROM
            (j.id,j.job_category_key,j.employment_type_key,j.city_name,
             (a.submitted_at AT TIME ZONE 'UTC')::date,a.application_source_key,a.application_status_key)
        )
    ) THEN RAISE EXCEPTION 'Application fact does not match source'; END IF;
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
