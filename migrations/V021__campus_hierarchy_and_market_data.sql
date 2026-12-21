-- V021: Detailed Campus Placement Hierarchy + Tier 3 Market Data
-- Adds: campus schema (academic_department, academic_program, academic_batch,
-- placement_drive, placement_eligibility) and market schema (salary_benchmark,
-- company_rating, trending_snapshot).

CREATE SCHEMA IF NOT EXISTS campus;
CREATE SCHEMA IF NOT EXISTS market;

-- ============================================================
-- 1) CAMPUS HIERARCHY (Tenant-scoped to University / TPO)
-- ============================================================

CREATE TABLE campus.academic_department (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id       uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    organisation_id uuid NOT NULL,
    code            varchar(30) NOT NULL,          -- e.g. 'CSE', 'ECE'
    name            varchar(150) NOT NULL,
    is_active       boolean NOT NULL DEFAULT true,
    created_at      timestamptz NOT NULL DEFAULT now(),
    created_by      uuid,
    updated_at      timestamptz NOT NULL DEFAULT now(),
    updated_by      uuid,
    CONSTRAINT uq_academic_department_tenant_id UNIQUE (id, tenant_id),
    CONSTRAINT uq_academic_department_code UNIQUE (tenant_id, code),
    CONSTRAINT fk_academic_department_org
        FOREIGN KEY (organisation_id, tenant_id)
        REFERENCES organisation.organisation(id, tenant_id) ON DELETE RESTRICT
);

CREATE TABLE campus.academic_program (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id       uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    department_id   uuid NOT NULL,
    code            varchar(30) NOT NULL,          -- e.g. 'BTECH-CSE'
    name            varchar(150) NOT NULL,
    degree_level    varchar(40) NOT NULL,          -- e.g. 'UG', 'PG', 'PHD'
    duration_years  smallint NOT NULL CHECK (duration_years BETWEEN 1 AND 8),
    is_active       boolean NOT NULL DEFAULT true,
    created_at      timestamptz NOT NULL DEFAULT now(),
    created_by      uuid,
    updated_at      timestamptz NOT NULL DEFAULT now(),
    updated_by      uuid,
    CONSTRAINT uq_academic_program_tenant_id UNIQUE (id, tenant_id),
    CONSTRAINT uq_academic_program_code UNIQUE (tenant_id, code),
    CONSTRAINT fk_academic_program_dept
        FOREIGN KEY (department_id, tenant_id)
        REFERENCES campus.academic_department(id, tenant_id) ON DELETE RESTRICT
);

CREATE TABLE campus.academic_batch (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id       uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    program_id      uuid NOT NULL,
    batch_label     varchar(40) NOT NULL,          -- e.g. 'CSE 2026'
    start_year      smallint NOT NULL CHECK (start_year BETWEEN 1990 AND 2100),
    graduation_year smallint NOT NULL CHECK (graduation_year >= start_year),
    is_active       boolean NOT NULL DEFAULT true,
    created_at      timestamptz NOT NULL DEFAULT now(),
    created_by      uuid,
    updated_at      timestamptz NOT NULL DEFAULT now(),
    updated_by      uuid,
    CONSTRAINT uq_academic_batch_tenant_id UNIQUE (id, tenant_id),
    CONSTRAINT uq_academic_batch_program_year UNIQUE (tenant_id, program_id, graduation_year),
    CONSTRAINT fk_academic_batch_program
        FOREIGN KEY (program_id, tenant_id)
        REFERENCES campus.academic_program(id, tenant_id) ON DELETE RESTRICT
);

CREATE TABLE campus.placement_drive (
    id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id          uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    drive_code         varchar(40) NOT NULL,       -- e.g. 'DRIVE-2026-03'
    title              varchar(200) NOT NULL,
    job_requirement_id uuid REFERENCES recruitment.job_requirement(id) ON DELETE RESTRICT,
    drive_status       varchar(30) NOT NULL DEFAULT 'draft'
                       CHECK (drive_status IN ('draft', 'open', 'closed', 'completed', 'cancelled')),
    min_cgpa           numeric(4,2) CHECK (min_cgpa IS NULL OR (min_cgpa >= 0 AND min_cgpa <= 10)),
    max_active_backlogs smallint CHECK (max_active_backlogs IS NULL OR max_active_backlogs >= 0),
    registration_start timestamptz,
    registration_end   timestamptz,
    drive_date         timestamptz,
    created_at         timestamptz NOT NULL DEFAULT now(),
    created_by         uuid,
    updated_at         timestamptz NOT NULL DEFAULT now(),
    updated_by         uuid,
    CONSTRAINT uq_placement_drive_tenant_id UNIQUE (id, tenant_id),
    CONSTRAINT uq_placement_drive_code UNIQUE (tenant_id, drive_code),
    CONSTRAINT ck_placement_drive_window
        CHECK (registration_end IS NULL OR registration_start IS NULL OR registration_end >= registration_start)
);

CREATE TABLE campus.placement_eligibility (
    id                   uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id            uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    placement_drive_id   uuid NOT NULL,
    academic_batch_id    uuid NOT NULL,
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    cgpa                 numeric(4,2) CHECK (cgpa IS NULL OR (cgpa >= 0 AND cgpa <= 10)),
    active_backlogs      smallint NOT NULL DEFAULT 0 CHECK (active_backlogs >= 0),
    eligibility_status   varchar(30) NOT NULL DEFAULT 'eligible'
                         CHECK (eligibility_status IN ('eligible', 'ineligible', 'opted_in', 'opted_out', 'placed')),
    evaluated_at         timestamptz NOT NULL DEFAULT now(),
    created_at           timestamptz NOT NULL DEFAULT now(),
    created_by           uuid,
    updated_at           timestamptz NOT NULL DEFAULT now(),
    updated_by           uuid,
    CONSTRAINT uq_placement_eligibility_drive_candidate
        UNIQUE (tenant_id, placement_drive_id, candidate_profile_id),
    CONSTRAINT fk_placement_eligibility_drive
        FOREIGN KEY (placement_drive_id, tenant_id)
        REFERENCES campus.placement_drive(id, tenant_id) ON DELETE RESTRICT,
    CONSTRAINT fk_placement_eligibility_batch
        FOREIGN KEY (academic_batch_id, tenant_id)
        REFERENCES campus.academic_batch(id, tenant_id) ON DELETE RESTRICT
);

CREATE INDEX idx_placement_eligibility_batch_drive
    ON campus.placement_eligibility (tenant_id, academic_batch_id, placement_drive_id, eligibility_status);

-- ============================================================
-- 2) TIER 3 MARKET DATA (Public / Platform-curated)
-- ============================================================

CREATE TABLE market.salary_benchmark (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    role_title      varchar(150) NOT NULL,
    country_code    char(2) NOT NULL REFERENCES master.country(country_code),
    city            varchar(100),
    experience_band varchar(30) NOT NULL,          -- e.g. '0-2y', '3-5y', '6-10y'
    currency_code   char(3) NOT NULL REFERENCES master.currency(currency_code),
    p25_amount      numeric(14,2) NOT NULL CHECK (p25_amount >= 0),
    p50_amount      numeric(14,2) NOT NULL CHECK (p50_amount >= p25_amount),
    p75_amount      numeric(14,2) NOT NULL CHECK (p75_amount >= p50_amount),
    sample_size     integer NOT NULL CHECK (sample_size > 0),
    period_label    varchar(20) NOT NULL,          -- e.g. '2026-Q4'
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_salary_benchmark_dim
        UNIQUE (role_title, country_code, city, experience_band, currency_code, period_label)
);

CREATE TABLE market.company_rating (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    organisation_id uuid NOT NULL REFERENCES organisation.organisation(id) ON DELETE RESTRICT,
    overall_rating  numeric(3,2) NOT NULL CHECK (overall_rating BETWEEN 1.00 AND 5.00),
    culture_rating  numeric(3,2) CHECK (culture_rating IS NULL OR culture_rating BETWEEN 1.00 AND 5.00),
    compensation_rating numeric(3,2) CHECK (compensation_rating IS NULL OR compensation_rating BETWEEN 1.00 AND 5.00),
    review_count    integer NOT NULL DEFAULT 0 CHECK (review_count >= 0),
    as_of_date      date NOT NULL,
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_company_rating_org_date UNIQUE (organisation_id, as_of_date)
);

CREATE TABLE market.trending_snapshot (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    snapshot_date   date NOT NULL,
    entity_type     varchar(30) NOT NULL
                    CHECK (entity_type IN ('skill', 'job_role', 'city', 'industry')),
    entity_key      varchar(120) NOT NULL,
    country_code    char(2) REFERENCES master.country(country_code),
    demand_count    integer NOT NULL CHECK (demand_count >= 0),
    growth_pct      numeric(6,2),
    rank_position   integer NOT NULL CHECK (rank_position > 0),
    created_at      timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_trending_snapshot_dim
        UNIQUE (snapshot_date, entity_type, entity_key, country_code)
);

CREATE INDEX idx_trending_snapshot_lookup
    ON market.trending_snapshot (snapshot_date DESC, entity_type, rank_position);

-- ============================================================
-- 3) RLS + updated_at TRIGGERS
-- ============================================================

DO $$
DECLARE
    tbl text;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'campus.academic_department',
        'campus.academic_program',
        'campus.academic_batch',
        'campus.placement_drive',
        'campus.placement_eligibility'
    ]
    LOOP
        EXECUTE format('ALTER TABLE %s ENABLE ROW LEVEL SECURITY;', tbl);
        EXECUTE format(
            'DROP POLICY IF EXISTS tenant_isolation_%s ON %s;',
            split_part(tbl, '.', 2), tbl
        );
        EXECUTE format(
            'CREATE POLICY tenant_isolation_%s ON %s
                USING (tenant_id = security.current_tenant_id() OR security.is_platform_admin())
                WITH CHECK (tenant_id = security.current_tenant_id() OR security.is_platform_admin());',
            split_part(tbl, '.', 2), tbl
        );
    END LOOP;
END;
$$;

-- Attach shared V020 set_updated_at() trigger to new mutable base tables
DO $$
DECLARE
    rec record;
BEGIN
    FOR rec IN
        SELECT c.table_schema, c.table_name
        FROM information_schema.columns c
        JOIN information_schema.tables t
          ON t.table_schema = c.table_schema
         AND t.table_name   = c.table_name
        WHERE c.column_name = 'updated_at'
          AND t.table_type  = 'BASE TABLE'
          AND c.table_schema IN ('campus', 'market')
    LOOP
        EXECUTE format(
            'DROP TRIGGER IF EXISTS trg_%I_set_updated_at ON %I.%I;',
            rec.table_name, rec.table_schema, rec.table_name
        );
        EXECUTE format(
            'CREATE TRIGGER trg_%I_set_updated_at BEFORE UPDATE ON %I.%I
             FOR EACH ROW EXECUTE FUNCTION security.set_updated_at();',
            rec.table_name, rec.table_schema, rec.table_name
        );
    END LOOP;
END;
$$;