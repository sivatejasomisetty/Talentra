-- Private reporting tables. Only the maintenance owner can refresh or read them.
-- Job versions describe observations, not inferred historical job attributes.
CREATE TABLE analytics.dim_day (
    day_key date PRIMARY KEY,
    month_start date GENERATED ALWAYS AS (day_key - (extract(day FROM day_key)::int - 1)) STORED
);
CREATE TABLE analytics.dim_source (
    source_key text PRIMARY KEY REFERENCES master.lookup_value(lookup_key),
    CHECK (split_part(source_key, '.', 1) = 'application_source')
);
CREATE TABLE analytics.dim_status (
    status_key text PRIMARY KEY REFERENCES master.lookup_value(lookup_key),
    CHECK (split_part(status_key, '.', 1) = 'application_status')
);
CREATE TABLE analytics.dim_job_version (
    job_key bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id),
    job_id uuid NOT NULL,
    category_key text NOT NULL,
    employment_key text NOT NULL,
    city text,
    observed_from timestamptz NOT NULL,
    observed_until timestamptz,
    UNIQUE (tenant_id, job_key),
    CHECK (observed_until IS NULL OR observed_until > observed_from),
    EXCLUDE USING gist (tenant_id WITH =, job_id WITH =,
                        tstzrange(observed_from, observed_until, '[)') WITH &&)
);
CREATE UNIQUE INDEX uq_mart_current_job ON analytics.dim_job_version(tenant_id,job_id)
    WHERE observed_until IS NULL;

CREATE TABLE analytics.fact_application (
    tenant_id uuid NOT NULL,
    application_id uuid NOT NULL,
    job_key bigint NOT NULL,
    submitted_day date NOT NULL REFERENCES analytics.dim_day(day_key),
    source_key text NOT NULL REFERENCES analytics.dim_source(source_key),
    status_key text NOT NULL REFERENCES analytics.dim_status(status_key),
    PRIMARY KEY (tenant_id, application_id),
    FOREIGN KEY (tenant_id, job_key) REFERENCES analytics.dim_job_version(tenant_id, job_key)
);
CREATE TABLE analytics.mart_refresh (
    tenant_id uuid PRIMARY KEY REFERENCES tenant.tenant(id),
    snapshot_at timestamptz NOT NULL,
    application_count bigint NOT NULL CHECK (application_count >= 0)
);
CREATE VIEW analytics.agg_job_source_day WITH (security_invoker=true) AS
SELECT tenant_id,job_key,submitted_day,source_key,status_key,count(*) AS applications
FROM analytics.fact_application
GROUP BY tenant_id,job_key,submitted_day,source_key,status_key;

-- Deny by default. A cached total cannot enforce every candidate visibility change.
ALTER TABLE analytics.dim_day ENABLE ROW LEVEL SECURITY;
ALTER TABLE analytics.dim_source ENABLE ROW LEVEL SECURITY;
ALTER TABLE analytics.dim_status ENABLE ROW LEVEL SECURITY;
ALTER TABLE analytics.dim_job_version ENABLE ROW LEVEL SECURITY;
ALTER TABLE analytics.fact_application ENABLE ROW LEVEL SECURITY;
ALTER TABLE analytics.mart_refresh ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON analytics.dim_day,analytics.dim_source,analytics.dim_status,
    analytics.dim_job_version,analytics.fact_application,analytics.mart_refresh,
    analytics.agg_job_source_day FROM PUBLIC;

CREATE FUNCTION analytics.refresh_application_mart(p_tenant uuid)
RETURNS bigint LANGUAGE plpgsql SECURITY INVOKER
SET search_path = pg_catalog
SET row_security = off
AS $$
DECLARE
    v_snapshot timestamptz := transaction_timestamp();
    v_count bigint;
BEGIN
    IF current_setting('transaction_isolation') NOT IN ('repeatable read','serializable') THEN
        RAISE EXCEPTION 'Use a fresh repeatable read transaction';
    END IF;
    IF p_tenant IS NULL OR NOT EXISTS (SELECT FROM tenant.tenant WHERE id=p_tenant) THEN
        RAISE EXCEPTION 'Unknown tenant';
    END IF;
    IF NOT pg_try_advisory_xact_lock(26001,hashtext(p_tenant::text)) THEN
        RAISE EXCEPTION 'Tenant refresh in progress' USING ERRCODE='55P03';
    END IF;
    IF EXISTS (SELECT FROM analytics.mart_refresh WHERE tenant_id=p_tenant AND snapshot_at >= v_snapshot) THEN
        RAISE EXCEPTION 'Use a newer transaction for refresh';
    END IF;

    INSERT INTO analytics.dim_source
    SELECT lookup_key FROM master.lookup_value WHERE split_part(lookup_key,'.',1)='application_source'
    ORDER BY lookup_key ON CONFLICT DO NOTHING;
    INSERT INTO analytics.dim_status
    SELECT lookup_key FROM master.lookup_value WHERE split_part(lookup_key,'.',1)='application_status'
    ORDER BY lookup_key ON CONFLICT DO NOTHING;
    INSERT INTO analytics.dim_day(day_key)
    SELECT DISTINCT (submitted_at AT TIME ZONE 'UTC')::date FROM recruitment.application
    WHERE tenant_id=p_tenant ORDER BY 1 ON CONFLICT DO NOTHING;

    UPDATE analytics.dim_job_version d SET observed_until=v_snapshot
    WHERE d.tenant_id=p_tenant AND d.observed_until IS NULL AND NOT EXISTS (
        SELECT FROM recruitment.job_requirement j
        WHERE j.tenant_id=p_tenant AND j.id=d.job_id AND j.deleted_at IS NULL
          AND (j.job_category_key,j.employment_type_key,j.city_name)
              IS NOT DISTINCT FROM (d.category_key,d.employment_key,d.city)
    );
    INSERT INTO analytics.dim_job_version
        (tenant_id,job_id,category_key,employment_key,city,observed_from)
    SELECT p_tenant,j.id,j.job_category_key,j.employment_type_key,j.city_name,v_snapshot
    FROM recruitment.job_requirement j
    WHERE j.tenant_id=p_tenant AND j.deleted_at IS NULL
      AND NOT EXISTS (SELECT FROM analytics.dim_job_version d
                      WHERE d.tenant_id=p_tenant AND d.job_id=j.id AND d.observed_until IS NULL);

    DELETE FROM analytics.fact_application f
    WHERE f.tenant_id=p_tenant AND NOT EXISTS (
        SELECT FROM recruitment.application a JOIN recruitment.job_requirement j
        ON j.id=a.job_requirement_id AND j.tenant_id=a.tenant_id
        WHERE a.tenant_id=p_tenant AND a.id=f.application_id AND j.deleted_at IS NULL
    );
    INSERT INTO analytics.fact_application AS f
        (tenant_id,application_id,job_key,submitted_day,source_key,status_key)
    SELECT p_tenant,a.id,d.job_key,(a.submitted_at AT TIME ZONE 'UTC')::date,
           a.application_source_key,a.application_status_key
    FROM recruitment.application a JOIN analytics.dim_job_version d
      ON d.tenant_id=a.tenant_id AND d.job_id=a.job_requirement_id AND d.observed_until IS NULL
    WHERE a.tenant_id=p_tenant
    ON CONFLICT (tenant_id,application_id) DO UPDATE
      SET job_key=excluded.job_key, submitted_day=excluded.submitted_day,
          source_key=excluded.source_key, status_key=excluded.status_key
    WHERE (f.job_key,f.submitted_day,f.source_key,f.status_key)
       IS DISTINCT FROM (excluded.job_key,excluded.submitted_day,excluded.source_key,excluded.status_key);

    SELECT count(*) INTO v_count FROM analytics.fact_application WHERE tenant_id=p_tenant;
    INSERT INTO analytics.mart_refresh VALUES (p_tenant,v_snapshot,v_count)
    ON CONFLICT (tenant_id) DO UPDATE SET snapshot_at=excluded.snapshot_at,
                                         application_count=excluded.application_count;
    RETURN v_count;
END $$;
REVOKE ALL ON FUNCTION analytics.refresh_application_mart(uuid) FROM PUBLIC;
