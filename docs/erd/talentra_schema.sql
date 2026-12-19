-- Talentra PostgreSQL 18 full schema bundle, generated from migrations/V001..V019.
-- Run only against a fresh, disposable development database. It includes reference/role seed rows from V008.
-- Do not run against production, main, or a database with existing Talentra migrations.
-- Runtime login roles are intentionally excluded; see scripts/create_app_role.sql and scripts/create_worker_role.sql.
-- Preferred workflow: use scripts/apply_migrations.py --apply for endpoint checks and migration checksum tracking.

CREATE TABLE IF NOT EXISTS public.tal_schema_migration (
    version varchar(20) PRIMARY KEY,
    file_name text NOT NULL,
    checksum char(64) NOT NULL,
    installed_at timestamptz NOT NULL DEFAULT now()
);

-- V001__foundation.sql | sha256=2e59b2042fc1a90c65a755ba4441bb1c73fe5839029906e2eeb51d2db1e9783f
BEGIN;
-- Talentra PostgreSQL 18 foundation. Apply only to an empty development branch.
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS btree_gist;

CREATE SCHEMA IF NOT EXISTS master;
CREATE SCHEMA IF NOT EXISTS identity;
CREATE SCHEMA IF NOT EXISTS security;
CREATE SCHEMA IF NOT EXISTS tenant;
CREATE SCHEMA IF NOT EXISTS organisation;
CREATE SCHEMA IF NOT EXISTS profile;
CREATE SCHEMA IF NOT EXISTS recruitment;
CREATE SCHEMA IF NOT EXISTS sourcing;
CREATE SCHEMA IF NOT EXISTS gig;
CREATE SCHEMA IF NOT EXISTS billing;
CREATE SCHEMA IF NOT EXISTS licensing;
CREATE SCHEMA IF NOT EXISTS communication;
CREATE SCHEMA IF NOT EXISTS integration;
CREATE SCHEMA IF NOT EXISTS analytics;
CREATE SCHEMA IF NOT EXISTS support;

-- Global surrogate key + domain + stable machine code. UI labels live in lookup_translation.
CREATE TABLE master.lookup_value (
    lookup_key text PRIMARY KEY,
    domain_code varchar(60) NOT NULL,
    code varchar(80) NOT NULL,
    sort_order integer NOT NULL DEFAULT 0,
    is_active boolean NOT NULL DEFAULT true,
    UNIQUE (domain_code, code),
    CHECK (lookup_key = domain_code || '.' || code)
);
CREATE TABLE master.lookup_translation (
    lookup_key text NOT NULL REFERENCES master.lookup_value(lookup_key) ON DELETE RESTRICT,
    language_code varchar(15) NOT NULL,
    display_name varchar(150) NOT NULL,
    description varchar(500),
    PRIMARY KEY (lookup_key, language_code)
);
CREATE TABLE master.currency (
    currency_code char(3) PRIMARY KEY,
    currency_name varchar(100) NOT NULL,
    minor_unit smallint NOT NULL DEFAULT 2 CHECK(minor_unit BETWEEN 0 AND 4),
    is_active boolean NOT NULL DEFAULT true
);
CREATE TABLE master.country (
    country_code char(2) PRIMARY KEY,
    country_name varchar(150) NOT NULL,
    default_currency_code char(3) REFERENCES master.currency(currency_code) ON DELETE RESTRICT,
    is_active boolean NOT NULL DEFAULT true
);
CREATE TABLE master.skill (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    skill_code varchar(80) NOT NULL UNIQUE,
    canonical_name varchar(150) NOT NULL,
    category_code varchar(50),
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE master.skill_alias (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    skill_id uuid NOT NULL REFERENCES master.skill(id) ON DELETE CASCADE,
    alias_text varchar(150) NOT NULL,
    language_code varchar(15) NOT NULL DEFAULT 'en',
    UNIQUE (skill_id, alias_text, language_code)
);

-- IdP owns credentials. Never store plaintext passwords, national IDs or card data here.
CREATE TABLE identity.user_account (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    external_auth_issuer varchar(200),
    external_auth_subject varchar(255),
    email varchar(254),
    phone_e164 varchar(16),
    phone_country_code char(2),
    preferred_language varchar(15) NOT NULL DEFAULT 'en',
    account_status_key text NOT NULL DEFAULT 'account_status.active' REFERENCES master.lookup_value(lookup_key),
    email_verified_at timestamptz,
    phone_verified_at timestamptz,
    last_login_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    deleted_at timestamptz,
    CHECK (email IS NULL OR email = lower(email)),
    CHECK (phone_e164 IS NULL OR phone_e164 ~ '^\+[1-9][0-9]{7,14}$'),
    CHECK ((external_auth_issuer IS NULL) = (external_auth_subject IS NULL))
);
CREATE UNIQUE INDEX uq_user_account_email_active ON identity.user_account(email)
    WHERE email IS NOT NULL AND deleted_at IS NULL;
CREATE UNIQUE INDEX uq_user_account_phone_active ON identity.user_account(phone_e164)
    WHERE phone_e164 IS NOT NULL AND deleted_at IS NULL;
CREATE UNIQUE INDEX uq_user_account_external_auth ON identity.user_account(external_auth_issuer, external_auth_subject)
    WHERE external_auth_issuer IS NOT NULL AND deleted_at IS NULL;

CREATE TABLE security.role_definition (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    role_code varchar(60) NOT NULL UNIQUE,
    role_name varchar(120) NOT NULL,
    scope_code varchar(30) NOT NULL CHECK (scope_code IN ('platform','tenant','organisation','resource','self')),
    description varchar(500),
    is_active boolean NOT NULL DEFAULT true
);
CREATE TABLE security.platform_role_grant (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    role_definition_id uuid NOT NULL REFERENCES security.role_definition(id) ON DELETE RESTRICT,
    granted_at timestamptz NOT NULL DEFAULT now(),
    granted_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    revoked_at timestamptz,
    CHECK (revoked_at IS NULL OR revoked_at >= granted_at)
);
CREATE UNIQUE INDEX uq_platform_role_grant_active ON security.platform_role_grant(user_account_id, role_definition_id)
    WHERE revoked_at IS NULL;

CREATE TABLE security.audit_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    occurred_at timestamptz NOT NULL DEFAULT now(),
    actor_user_id uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    tenant_id uuid,
    action_code varchar(80) NOT NULL,
    resource_type varchar(80) NOT NULL,
    resource_id uuid,
    outcome_code varchar(30) NOT NULL DEFAULT 'success',
    request_id varchar(100),
    source_ip inet,
    user_agent varchar(500),
    metadata jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_audit_event_tenant_time ON security.audit_event(tenant_id, occurred_at DESC);
CREATE INDEX idx_audit_event_resource ON security.audit_event(resource_type, resource_id, occurred_at DESC);
CREATE TABLE security.error_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    occurred_at timestamptz NOT NULL DEFAULT now(),
    correlation_id varchar(100),
    service_name varchar(100) NOT NULL,
    error_code varchar(100) NOT NULL,
    severity_code varchar(20) NOT NULL,
    message varchar(1000) NOT NULL,
    metadata jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_error_event_time ON security.error_event(occurred_at DESC);

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V001', 'V001__foundation.sql', '2e59b2042fc1a90c65a755ba4441bb1c73fe5839029906e2eeb51d2db1e9783f');
COMMIT;

-- V002__tenant_organisation_profile.sql | sha256=e3f866e670d919ff547693880adaa925731df9e2ab9f03a49b7a6f77864eb840
BEGIN;
-- Tenant workspace plane and canonical person-owned candidate profile plane.
CREATE TABLE tenant.tenant (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_code varchar(60) NOT NULL UNIQUE,
    tenant_name varchar(180) NOT NULL,
    tenant_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    tenant_status_key text NOT NULL DEFAULT 'tenant_status.active' REFERENCES master.lookup_value(lookup_key),
    default_language varchar(15) NOT NULL DEFAULT 'en',
    default_country_code char(2) REFERENCES master.country(country_code) ON DELETE RESTRICT,
    branding jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    deleted_at timestamptz
);
CREATE TABLE tenant.tenant_membership (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    membership_status_key text NOT NULL DEFAULT 'membership_status.active' REFERENCES master.lookup_value(lookup_key),
    joined_at timestamptz NOT NULL DEFAULT now(),
    ended_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    UNIQUE (tenant_id, user_account_id),
    CHECK (ended_at IS NULL OR ended_at >= joined_at)
);
CREATE INDEX idx_tenant_membership_user ON tenant.tenant_membership(user_account_id, membership_status_key);
CREATE TABLE tenant.tenant_role_grant (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    role_definition_id uuid NOT NULL REFERENCES security.role_definition(id) ON DELETE RESTRICT,
    granted_at timestamptz NOT NULL DEFAULT now(),
    granted_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    revoked_at timestamptz,
    FOREIGN KEY (tenant_id,user_account_id) REFERENCES tenant.tenant_membership(tenant_id,user_account_id) ON DELETE RESTRICT,
    CHECK (revoked_at IS NULL OR revoked_at >= granted_at)
);
CREATE UNIQUE INDEX uq_tenant_role_grant_active ON tenant.tenant_role_grant(tenant_id,user_account_id,role_definition_id)
    WHERE revoked_at IS NULL;
CREATE INDEX idx_tenant_role_grant_user ON tenant.tenant_role_grant(user_account_id, tenant_id) WHERE revoked_at IS NULL;

CREATE TABLE organisation.organisation (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    parent_organisation_id uuid,
    organisation_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    legal_name varchar(200) NOT NULL,
    display_name varchar(180) NOT NULL,
    website_url varchar(500),
    registration_country_code char(2) REFERENCES master.country(country_code) ON DELETE RESTRICT,
    verification_status_key text NOT NULL DEFAULT 'verification_status.pending' REFERENCES master.lookup_value(lookup_key),
    is_client boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    deleted_at timestamptz,
    UNIQUE (id, tenant_id),
    FOREIGN KEY(parent_organisation_id,tenant_id) REFERENCES organisation.organisation(id,tenant_id) ON DELETE RESTRICT
);
CREATE INDEX idx_organisation_tenant ON organisation.organisation(tenant_id, organisation_type_key);
CREATE TABLE organisation.organisation_identifier (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    organisation_id uuid NOT NULL REFERENCES organisation.organisation(id) ON DELETE RESTRICT,
    country_code char(2) NOT NULL REFERENCES master.country(country_code) ON DELETE RESTRICT,
    identifier_type_code varchar(40) NOT NULL,
    identifier_value_token varchar(255) NOT NULL,
    verification_status_key text NOT NULL DEFAULT 'verification_status.pending' REFERENCES master.lookup_value(lookup_key),
    verified_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    UNIQUE (country_code, identifier_type_code, identifier_value_token)
);
CREATE TABLE organisation.organisation_location (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    organisation_id uuid NOT NULL REFERENCES organisation.organisation(id) ON DELETE RESTRICT,
    location_name varchar(150),
    address_line_1 varchar(200),
    address_line_2 varchar(200),
    city_name varchar(120),
    region_name varchar(120),
    postal_code varchar(30),
    country_code char(2) NOT NULL REFERENCES master.country(country_code) ON DELETE RESTRICT,
    time_zone varchar(80),
    latitude numeric(9,6),
    longitude numeric(9,6),
    is_primary boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    CHECK (latitude IS NULL OR latitude BETWEEN -90 AND 90),
    CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180)
);
CREATE INDEX idx_organisation_location_org ON organisation.organisation_location(organisation_id);
CREATE TABLE organisation.organisation_membership (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    organisation_id uuid NOT NULL,
    user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    organisation_role_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    membership_status_key text NOT NULL DEFAULT 'membership_status.active' REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    FOREIGN KEY (organisation_id, tenant_id) REFERENCES organisation.organisation(id, tenant_id) ON DELETE RESTRICT,
    FOREIGN KEY (tenant_id,user_account_id) REFERENCES tenant.tenant_membership(tenant_id,user_account_id) ON DELETE RESTRICT,
    UNIQUE (organisation_id, user_account_id)
);
CREATE INDEX idx_organisation_membership_user ON organisation.organisation_membership(user_account_id, tenant_id);

-- Global candidate-owned profile. One canonical profile may affiliate with multiple tenants.
CREATE TABLE profile.candidate_profile (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_account_id uuid NOT NULL UNIQUE REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    full_name varchar(150) NOT NULL,
    headline varchar(200),
    summary text,
    date_of_birth date,
    current_country_code char(2) REFERENCES master.country(country_code) ON DELETE RESTRICT,
    current_city_name varchar(120),
    total_experience_months integer NOT NULL DEFAULT 0 CHECK (total_experience_months >= 0),
    profile_visibility_key text NOT NULL DEFAULT 'profile_visibility.private' REFERENCES master.lookup_value(lookup_key),
    profile_completion_score numeric(5,2) NOT NULL DEFAULT 0 CHECK (profile_completion_score BETWEEN 0 AND 100),
    preferred_language varchar(15) NOT NULL DEFAULT 'en',
    profile_status_key text NOT NULL DEFAULT 'profile_status.active' REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    updated_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    deleted_at timestamptz
);
CREATE INDEX idx_candidate_profile_name ON profile.candidate_profile USING gin
    (to_tsvector('simple', coalesce(full_name,'') || ' ' || coalesce(headline,'')));
CREATE INDEX idx_candidate_profile_country ON profile.candidate_profile(current_country_code,current_city_name);
CREATE TABLE profile.candidate_contact (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    contact_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    contact_value varchar(254) NOT NULL,
    is_primary boolean NOT NULL DEFAULT false,
    is_verified boolean NOT NULL DEFAULT false,
    visibility_key text NOT NULL DEFAULT 'visibility.private' REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL
);
CREATE INDEX idx_candidate_contact_profile ON profile.candidate_contact(candidate_profile_id);
CREATE TABLE profile.candidate_education (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    institution_name varchar(200) NOT NULL,
    qualification_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    field_of_study varchar(150),
    start_month date,
    end_month date,
    grade_value varchar(40),
    grade_scale varchar(40),
    country_code char(2) REFERENCES master.country(country_code) ON DELETE RESTRICT,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    CHECK (end_month IS NULL OR start_month IS NULL OR end_month >= start_month)
);
CREATE INDEX idx_candidate_education_profile ON profile.candidate_education(candidate_profile_id);
CREATE TABLE profile.candidate_experience (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    organisation_name varchar(200) NOT NULL,
    job_title varchar(150) NOT NULL,
    employment_type_key text REFERENCES master.lookup_value(lookup_key),
    start_month date,
    end_month date,
    is_current boolean NOT NULL DEFAULT false,
    description text,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    CHECK (end_month IS NULL OR start_month IS NULL OR end_month >= start_month),
    CHECK (NOT is_current OR end_month IS NULL)
);
CREATE INDEX idx_candidate_experience_profile ON profile.candidate_experience(candidate_profile_id);
CREATE TABLE profile.candidate_skill (
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    skill_id uuid NOT NULL REFERENCES master.skill(id) ON DELETE RESTRICT,
    proficiency_key text NOT NULL DEFAULT 'proficiency.working' REFERENCES master.lookup_value(lookup_key),
    years_experience numeric(4,1) CHECK (years_experience IS NULL OR years_experience >= 0),
    is_primary boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    PRIMARY KEY (candidate_profile_id, skill_id)
);
CREATE INDEX idx_candidate_skill_skill ON profile.candidate_skill(skill_id,candidate_profile_id);
CREATE TABLE profile.candidate_language (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    language_code varchar(15) NOT NULL,
    proficiency_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    UNIQUE (candidate_profile_id, language_code)
);
CREATE TABLE profile.candidate_project (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    project_name varchar(180) NOT NULL,
    role_name varchar(150),
    description text,
    start_date date,
    end_date date,
    project_url varchar(500),
    outcome varchar(500),
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    CHECK (end_date IS NULL OR start_date IS NULL OR end_date >= start_date)
);
CREATE TABLE profile.resume_document (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    version_number integer NOT NULL CHECK (version_number > 0),
    object_storage_key varchar(500) NOT NULL,
    file_name varchar(255) NOT NULL,
    mime_type varchar(120) NOT NULL,
    file_size_bytes bigint NOT NULL CHECK (file_size_bytes > 0),
    sha256_checksum char(64) NOT NULL,
    document_status_key text NOT NULL DEFAULT 'document_status.quarantined' REFERENCES master.lookup_value(lookup_key),
    language_code varchar(15),
    is_current boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    UNIQUE (candidate_profile_id,version_number)
);
CREATE UNIQUE INDEX uq_resume_current_per_candidate ON profile.resume_document(candidate_profile_id)
    WHERE is_current AND document_status_key='document_status.clean';

CREATE TABLE profile.candidate_tenant_affiliation (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    affiliation_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    external_student_or_member_ref varchar(120),
    start_date date,
    end_date date,
    affiliation_status_key text NOT NULL DEFAULT 'affiliation_status.active' REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    UNIQUE (tenant_id,candidate_profile_id,affiliation_type_key),
    CHECK (end_date IS NULL OR start_date IS NULL OR end_date >= start_date)
);
CREATE INDEX idx_candidate_affiliation_tenant ON profile.candidate_tenant_affiliation(tenant_id,affiliation_status_key);
CREATE TABLE profile.candidate_access_grant (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    purpose_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    granted_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz,
    revoked_at timestamptz,
    granted_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    CHECK (expires_at IS NULL OR expires_at > granted_at),
    CHECK (revoked_at IS NULL OR revoked_at >= granted_at)
);
CREATE INDEX idx_candidate_access_grant_active ON profile.candidate_access_grant(candidate_profile_id,tenant_id)
    WHERE revoked_at IS NULL;
CREATE TABLE profile.blocked_party (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    blocked_user_account_id uuid REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    blocked_organisation_id uuid REFERENCES organisation.organisation(id) ON DELETE RESTRICT,
    block_reason_key text REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(),
    created_by uuid REFERENCES identity.user_account(id) ON DELETE SET NULL,
    revoked_at timestamptz,
    CHECK (num_nonnulls(blocked_user_account_id,blocked_organisation_id)=1)
);
CREATE UNIQUE INDEX uq_blocked_party_user_active ON profile.blocked_party(candidate_profile_id,blocked_user_account_id)
    WHERE blocked_user_account_id IS NOT NULL AND revoked_at IS NULL;
CREATE UNIQUE INDEX uq_blocked_party_org_active ON profile.blocked_party(candidate_profile_id,blocked_organisation_id)
    WHERE blocked_organisation_id IS NOT NULL AND revoked_at IS NULL;

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V002', 'V002__tenant_organisation_profile.sql', 'e3f866e670d919ff547693880adaa925731df9e2ab9f03a49b7a6f77864eb840');
COMMIT;

-- V003__recruitment_and_sourcing.sql | sha256=22bf22d24c75d587a9824ab4dc2ced68b99ed8b49b8255a6d3b93e0d7c3b97c4
BEGIN;
-- Recruitment pipeline and consultant sourcing. Applications are owned by the job's employer tenant.
CREATE TABLE recruitment.job_requirement (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    organisation_id uuid NOT NULL,
    public_id varchar(40) NOT NULL UNIQUE,
    title varchar(200) NOT NULL,
    description text NOT NULL,
    job_category_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    employment_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    work_arrangement_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    job_status_key text NOT NULL DEFAULT 'job_status.draft' REFERENCES master.lookup_value(lookup_key),
    seniority_key text REFERENCES master.lookup_value(lookup_key),
    country_code char(2) REFERENCES master.country(country_code),
    city_name varchar(120),
    positions_available integer NOT NULL DEFAULT 1 CHECK (positions_available > 0),
    minimum_experience_months integer CHECK (minimum_experience_months IS NULL OR minimum_experience_months >= 0),
    maximum_experience_months integer CHECK (maximum_experience_months IS NULL OR maximum_experience_months >= 0),
    salary_min numeric(14,2), salary_max numeric(14,2), salary_currency_code char(3) REFERENCES master.currency(currency_code),
    salary_period_key text REFERENCES master.lookup_value(lookup_key),
    open_to_consultants boolean NOT NULL DEFAULT false,
    published_at timestamptz, application_deadline timestamptz,
    source_system varchar(80), source_record_id varchar(160),
    row_version integer NOT NULL DEFAULT 1 CHECK (row_version > 0),
    created_at timestamptz NOT NULL DEFAULT now(), created_by uuid REFERENCES identity.user_account(id),
    updated_at timestamptz NOT NULL DEFAULT now(), updated_by uuid REFERENCES identity.user_account(id),
    deleted_at timestamptz,
    FOREIGN KEY (organisation_id,tenant_id) REFERENCES organisation.organisation(id,tenant_id) ON DELETE RESTRICT,
    CHECK (maximum_experience_months IS NULL OR minimum_experience_months IS NULL OR maximum_experience_months >= minimum_experience_months),
    CHECK (salary_min IS NULL OR salary_min >= 0), CHECK (salary_max IS NULL OR salary_max >= 0),
    CHECK (salary_max IS NULL OR salary_min IS NULL OR salary_max >= salary_min),
    CHECK ((salary_min IS NULL AND salary_max IS NULL AND salary_currency_code IS NULL) OR salary_currency_code IS NOT NULL),
    CHECK (application_deadline IS NULL OR published_at IS NULL OR application_deadline >= published_at),
    UNIQUE (id,tenant_id)
);
CREATE INDEX idx_job_requirement_tenant_status ON recruitment.job_requirement(tenant_id,job_status_key,published_at DESC) WHERE deleted_at IS NULL;
CREATE INDEX idx_job_requirement_org_status ON recruitment.job_requirement(organisation_id,job_status_key,published_at DESC) WHERE deleted_at IS NULL;
CREATE INDEX idx_job_requirement_search ON recruitment.job_requirement USING gin(to_tsvector('english',coalesce(title,'') || ' ' || coalesce(description,'')));
CREATE INDEX idx_job_requirement_public_search ON recruitment.job_requirement(country_code,city_name,job_category_key,published_at DESC)
 WHERE job_status_key='job_status.published' AND deleted_at IS NULL;
CREATE UNIQUE INDEX uq_job_requirement_source_record ON recruitment.job_requirement(source_system,source_record_id) WHERE source_system IS NOT NULL AND source_record_id IS NOT NULL;
CREATE TABLE recruitment.job_skill (
    job_requirement_id uuid NOT NULL REFERENCES recruitment.job_requirement(id) ON DELETE CASCADE,
    skill_id uuid NOT NULL REFERENCES master.skill(id) ON DELETE RESTRICT,
    is_required boolean NOT NULL DEFAULT true,
    minimum_years numeric(4,1) CHECK (minimum_years IS NULL OR minimum_years >= 0),
    PRIMARY KEY(job_requirement_id,skill_id)
);
CREATE INDEX idx_job_skill_skill ON recruitment.job_skill(skill_id,job_requirement_id);
CREATE TABLE recruitment.job_team_member (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    job_requirement_id uuid NOT NULL,
    user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    member_role_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    assigned_at timestamptz NOT NULL DEFAULT now(), assigned_by uuid REFERENCES identity.user_account(id),
    revoked_at timestamptz, revoked_by uuid REFERENCES identity.user_account(id),
    FOREIGN KEY(job_requirement_id,tenant_id) REFERENCES recruitment.job_requirement(id,tenant_id) ON DELETE RESTRICT,
    FOREIGN KEY(tenant_id,user_account_id) REFERENCES tenant.tenant_membership(tenant_id,user_account_id) ON DELETE RESTRICT,
    CHECK (revoked_at IS NULL OR revoked_at >= assigned_at)
);
CREATE UNIQUE INDEX uq_job_team_member_active ON recruitment.job_team_member(job_requirement_id,user_account_id) WHERE revoked_at IS NULL;
CREATE INDEX idx_job_team_member_user ON recruitment.job_team_member(user_account_id,tenant_id) WHERE revoked_at IS NULL;

CREATE TABLE recruitment.application (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    job_requirement_id uuid NOT NULL,
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    attempt_number smallint NOT NULL DEFAULT 1 CHECK (attempt_number > 0),
    application_status_key text NOT NULL DEFAULT 'application_status.applied' REFERENCES master.lookup_value(lookup_key),
    application_source_key text NOT NULL DEFAULT 'application_source.direct' REFERENCES master.lookup_value(lookup_key),
    cover_note text, submitted_at timestamptz NOT NULL DEFAULT now(), withdrawn_at timestamptz,
    row_version integer NOT NULL DEFAULT 1 CHECK (row_version > 0),
    created_at timestamptz NOT NULL DEFAULT now(), created_by uuid REFERENCES identity.user_account(id),
    updated_at timestamptz NOT NULL DEFAULT now(), updated_by uuid REFERENCES identity.user_account(id),
    FOREIGN KEY(job_requirement_id,tenant_id) REFERENCES recruitment.job_requirement(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(job_requirement_id,candidate_profile_id,attempt_number)
);
CREATE UNIQUE INDEX uq_application_active_pair ON recruitment.application(job_requirement_id,candidate_profile_id)
 WHERE application_status_key IN ('application_status.applied','application_status.screening','application_status.shortlisted','application_status.interview','application_status.offered');
CREATE INDEX idx_application_job_status_time ON recruitment.application(job_requirement_id,application_status_key,submitted_at DESC);
CREATE INDEX idx_application_candidate_time ON recruitment.application(candidate_profile_id,submitted_at DESC);
CREATE INDEX idx_application_tenant_time ON recruitment.application(tenant_id,submitted_at DESC);
CREATE TABLE recruitment.application_status_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    application_id uuid NOT NULL REFERENCES recruitment.application(id) ON DELETE RESTRICT,
    previous_status_key text REFERENCES master.lookup_value(lookup_key),
    new_status_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    changed_at timestamptz NOT NULL DEFAULT now(), changed_by uuid REFERENCES identity.user_account(id),
    note varchar(1000), metadata jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_application_status_event_app_time ON recruitment.application_status_event(application_id,changed_at DESC);
CREATE TABLE recruitment.application_visibility_grant (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    application_id uuid NOT NULL REFERENCES recruitment.application(id) ON DELETE RESTRICT,
    tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    purpose_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    granted_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz, revoked_at timestamptz,
    granted_by uuid REFERENCES identity.user_account(id),
    CHECK(expires_at IS NULL OR expires_at > granted_at), CHECK(revoked_at IS NULL OR revoked_at >= granted_at)
);
CREATE INDEX idx_application_visibility_active ON recruitment.application_visibility_grant(tenant_id,application_id) WHERE revoked_at IS NULL;

CREATE TABLE recruitment.job_questionnaire (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), job_requirement_id uuid NOT NULL REFERENCES recruitment.job_requirement(id) ON DELETE CASCADE,
    title varchar(180) NOT NULL, is_required boolean NOT NULL DEFAULT false, created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE(job_requirement_id,id)
);
CREATE TABLE recruitment.questionnaire_question (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), questionnaire_id uuid NOT NULL REFERENCES recruitment.job_questionnaire(id) ON DELETE CASCADE,
    question_text text NOT NULL, question_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    display_order integer NOT NULL DEFAULT 0, is_required boolean NOT NULL DEFAULT false,
    UNIQUE(questionnaire_id,id), UNIQUE(questionnaire_id,display_order)
);
CREATE TABLE recruitment.question_option (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), question_id uuid NOT NULL REFERENCES recruitment.questionnaire_question(id) ON DELETE CASCADE,
    option_text varchar(500) NOT NULL, display_order integer NOT NULL DEFAULT 0, UNIQUE(question_id,display_order), UNIQUE(question_id,id), UNIQUE(id,question_id)
);
CREATE TABLE recruitment.application_answer (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), application_id uuid NOT NULL REFERENCES recruitment.application(id) ON DELETE RESTRICT,
    question_id uuid NOT NULL REFERENCES recruitment.questionnaire_question(id) ON DELETE RESTRICT,
    answer_text text, answered_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE(application_id,question_id), UNIQUE(id,question_id)
);
CREATE TABLE recruitment.application_answer_option (
    application_answer_id uuid NOT NULL, question_option_id uuid NOT NULL, question_id uuid NOT NULL,
    PRIMARY KEY(application_answer_id,question_option_id),
    FOREIGN KEY(application_answer_id,question_id) REFERENCES recruitment.application_answer(id,question_id) ON DELETE CASCADE,
    FOREIGN KEY(question_option_id,question_id) REFERENCES recruitment.question_option(id,question_id) ON DELETE RESTRICT
);
CREATE TABLE recruitment.saved_job (
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    job_requirement_id uuid NOT NULL REFERENCES recruitment.job_requirement(id) ON DELETE CASCADE,
    saved_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(candidate_profile_id,job_requirement_id)
);
CREATE TABLE recruitment.profile_access_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    actor_user_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    tenant_id uuid REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    access_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    purpose_key text REFERENCES master.lookup_value(lookup_key), credit_ledger_entry_id uuid,
    occurred_at timestamptz NOT NULL DEFAULT now(), metadata jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_profile_access_candidate_time ON recruitment.profile_access_event(candidate_profile_id,occurred_at DESC);
CREATE INDEX idx_profile_access_tenant_type_time ON recruitment.profile_access_event(tenant_id,access_type_key,occurred_at DESC);

CREATE TABLE sourcing.sourcing_request (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    job_requirement_id uuid NOT NULL, requester_user_id uuid NOT NULL REFERENCES identity.user_account(id),
    request_status_key text NOT NULL DEFAULT 'sourcing_request_status.open' REFERENCES master.lookup_value(lookup_key),
    brief text, target_count integer NOT NULL DEFAULT 1 CHECK(target_count > 0), due_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY(job_requirement_id,tenant_id) REFERENCES recruitment.job_requirement(id,tenant_id) ON DELETE RESTRICT,
    FOREIGN KEY(tenant_id,requester_user_id) REFERENCES tenant.tenant_membership(tenant_id,user_account_id) ON DELETE RESTRICT,
    UNIQUE(id,tenant_id)
);
CREATE INDEX idx_sourcing_request_job ON sourcing.sourcing_request(job_requirement_id,request_status_key);
CREATE TABLE sourcing.consultant_engagement (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    sourcing_request_id uuid NOT NULL REFERENCES sourcing.sourcing_request(id) ON DELETE RESTRICT,
    consultant_user_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    engagement_status_key text NOT NULL DEFAULT 'engagement_status.invited' REFERENCES master.lookup_value(lookup_key),
    invited_at timestamptz NOT NULL DEFAULT now(), responded_at timestamptz, accepted_at timestamptz, revoked_at timestamptz,
    FOREIGN KEY(tenant_id,consultant_user_id) REFERENCES tenant.tenant_membership(tenant_id,user_account_id) ON DELETE RESTRICT,
    UNIQUE(sourcing_request_id,consultant_user_id), UNIQUE(id,tenant_id),
    CHECK(accepted_at IS NULL OR responded_at IS NOT NULL)
);
CREATE INDEX idx_consultant_engagement_user ON sourcing.consultant_engagement(consultant_user_id,engagement_status_key);
CREATE TABLE sourcing.sourced_candidate (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    consultant_engagement_id uuid NOT NULL, candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    sourced_candidate_status_key text NOT NULL DEFAULT 'sourced_candidate_status.submitted' REFERENCES master.lookup_value(lookup_key),
    submitted_at timestamptz NOT NULL DEFAULT now(), reviewed_at timestamptz, reviewed_by uuid REFERENCES identity.user_account(id),
    FOREIGN KEY(consultant_engagement_id,tenant_id) REFERENCES sourcing.consultant_engagement(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(consultant_engagement_id,candidate_profile_id)
);
CREATE TABLE sourcing.outreach_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    actor_user_id uuid NOT NULL REFERENCES identity.user_account(id), candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id),
    channel_key text NOT NULL REFERENCES master.lookup_value(lookup_key), outcome_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    occurred_at timestamptz NOT NULL DEFAULT now(), provider_reference varchar(180), metadata jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_outreach_candidate_time ON sourcing.outreach_event(candidate_profile_id,occurred_at DESC);
CREATE INDEX idx_sourced_candidate_engagement_status ON sourcing.sourced_candidate(consultant_engagement_id,sourced_candidate_status_key);

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V003', 'V003__recruitment_and_sourcing.sql', '22bf22d24c75d587a9824ab4dc2ced68b99ed8b49b8255a6d3b93e0d7c3b97c4');
COMMIT;

-- V004__gig_marketplace.sql | sha256=5c9f8ffb95433dfcf0869864bd107f9778fc9904f62457987939fb103bfd36c2
BEGIN;
-- Gig is intentionally separate from standard recruitment: its availability and fulfilment semantics differ.
CREATE TABLE gig.gig_worker_profile (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL UNIQUE REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    public_name varchar(150) NOT NULL, bio text, home_country_code char(2) REFERENCES master.country(country_code),
    worker_status_key text NOT NULL DEFAULT 'gig_worker_status.active' REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE gig.gig_service_offering (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), gig_worker_profile_id uuid NOT NULL REFERENCES gig.gig_worker_profile(id) ON DELETE RESTRICT,
    category_key text NOT NULL REFERENCES master.lookup_value(lookup_key), title varchar(180) NOT NULL, description text,
    rate_amount numeric(14,2) NOT NULL CHECK(rate_amount >= 0), currency_code char(3) NOT NULL REFERENCES master.currency(currency_code),
    rate_unit_key text NOT NULL REFERENCES master.lookup_value(lookup_key), is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_gig_service_category ON gig.gig_service_offering(category_key,is_active);
CREATE TABLE gig.worker_availability (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), gig_worker_profile_id uuid NOT NULL REFERENCES gig.gig_worker_profile(id) ON DELETE RESTRICT,
    availability_status_key text NOT NULL REFERENCES master.lookup_value(lookup_key), available_window tstzrange NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(), CHECK(NOT isempty(available_window)), CHECK(lower_inc(available_window) AND NOT upper_inc(available_window))
);
ALTER TABLE gig.worker_availability ADD CONSTRAINT ex_worker_availability_no_overlap
 EXCLUDE USING gist(gig_worker_profile_id WITH =, available_window WITH &&) WHERE (availability_status_key='gig_availability_status.available');
CREATE TABLE gig.gig_request (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    requester_organisation_id uuid NOT NULL, public_id varchar(40) NOT NULL UNIQUE, title varchar(200) NOT NULL, description text NOT NULL,
    service_category_key text NOT NULL REFERENCES master.lookup_value(lookup_key), request_status_key text NOT NULL DEFAULT 'gig_request_status.open' REFERENCES master.lookup_value(lookup_key),
    start_at timestamptz NOT NULL, end_at timestamptz NOT NULL, capacity integer NOT NULL DEFAULT 1 CHECK(capacity > 0), accepted_count integer NOT NULL DEFAULT 0 CHECK(accepted_count >= 0),
    pricing_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key), price_amount numeric(14,2) NOT NULL CHECK(price_amount >= 0), currency_code char(3) NOT NULL REFERENCES master.currency(currency_code),
    external_fulfilment_required boolean NOT NULL DEFAULT true, created_at timestamptz NOT NULL DEFAULT now(), created_by uuid REFERENCES identity.user_account(id),
    updated_at timestamptz NOT NULL DEFAULT now(), CHECK(end_at > start_at), CHECK(accepted_count <= capacity),
    FOREIGN KEY(requester_organisation_id,tenant_id) REFERENCES organisation.organisation(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(id,tenant_id)
);
CREATE INDEX idx_gig_request_tenant_status_window ON gig.gig_request(tenant_id,request_status_key,start_at);
CREATE INDEX idx_gig_request_public_open ON gig.gig_request(start_at) WHERE request_status_key='gig_request_status.open';
CREATE TABLE gig.gig_application (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    gig_request_id uuid NOT NULL, gig_worker_profile_id uuid NOT NULL REFERENCES gig.gig_worker_profile(id) ON DELETE RESTRICT,
    application_status_key text NOT NULL DEFAULT 'gig_application_status.applied' REFERENCES master.lookup_value(lookup_key),
    cover_note text, applied_at timestamptz NOT NULL DEFAULT now(), reviewed_at timestamptz, reviewed_by uuid REFERENCES identity.user_account(id),
    FOREIGN KEY(gig_request_id,tenant_id) REFERENCES gig.gig_request(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(gig_request_id,gig_worker_profile_id), UNIQUE(id,tenant_id)
);
CREATE INDEX idx_gig_application_request_status ON gig.gig_application(gig_request_id,application_status_key,applied_at);
CREATE TABLE gig.gig_assignment (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    gig_application_id uuid NOT NULL UNIQUE, gig_worker_profile_id uuid NOT NULL REFERENCES gig.gig_worker_profile(id) ON DELETE RESTRICT,
    gig_request_id uuid NOT NULL, start_at timestamptz NOT NULL, end_at timestamptz NOT NULL,
    assignment_status_key text NOT NULL DEFAULT 'gig_assignment_status.assigned' REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), CHECK(end_at > start_at),
    FOREIGN KEY(gig_application_id,tenant_id) REFERENCES gig.gig_application(id,tenant_id) ON DELETE RESTRICT,
    FOREIGN KEY(gig_request_id,tenant_id) REFERENCES gig.gig_request(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(id,tenant_id)
);
ALTER TABLE gig.gig_assignment ADD CONSTRAINT ex_gig_assignment_worker_overlap
 EXCLUDE USING gist(gig_worker_profile_id WITH =, tstzrange(start_at,end_at,'[)') WITH &&)
 WHERE (assignment_status_key IN ('gig_assignment_status.assigned','gig_assignment_status.in_progress'));
CREATE INDEX idx_gig_assignment_request_status ON gig.gig_assignment(gig_request_id,assignment_status_key);
CREATE TABLE gig.worker_list_entry (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    organisation_id uuid NOT NULL, gig_worker_profile_id uuid NOT NULL REFERENCES gig.gig_worker_profile(id) ON DELETE RESTRICT,
    list_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key), note varchar(500), created_at timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY(organisation_id,tenant_id) REFERENCES organisation.organisation(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(organisation_id,gig_worker_profile_id,list_type_key)
);
CREATE TABLE gig.gig_rating (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), gig_assignment_id uuid NOT NULL REFERENCES gig.gig_assignment(id) ON DELETE RESTRICT,
    rater_user_id uuid NOT NULL REFERENCES identity.user_account(id), rating smallint NOT NULL CHECK(rating BETWEEN 1 AND 5),
    review_text varchar(1500), created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(gig_assignment_id,rater_user_id)
);
CREATE TABLE gig.external_fulfilment_reference (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), gig_assignment_id uuid NOT NULL UNIQUE REFERENCES gig.gig_assignment(id) ON DELETE RESTRICT,
    provider_code varchar(80) NOT NULL, external_reference varchar(180) NOT NULL, external_status varchar(80),
    estimated_earnings numeric(14,2), total_earnings numeric(14,2), projected_earnings numeric(14,2), currency_code char(3) REFERENCES master.currency(currency_code),
    last_reconciled_at timestamptz, raw_payload_hash char(64), created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE(provider_code,external_reference)
);

-- Accept one application atomically. Request row lock serialises capacity decisions; exclusion constraint blocks worker overlap.
CREATE OR REPLACE FUNCTION gig.accept_gig_application(p_application_id uuid, p_reviewer_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,gig,master,identity AS $$
DECLARE v_app gig.gig_application%ROWTYPE; v_request gig.gig_request%ROWTYPE; v_assignment_id uuid;
BEGIN
  SELECT * INTO v_app FROM gig.gig_application WHERE id=p_application_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Gig application not found' USING ERRCODE='P0002'; END IF;
  SELECT * INTO v_request FROM gig.gig_request WHERE id=v_app.gig_request_id FOR UPDATE;
  IF v_app.application_status_key <> 'gig_application_status.applied' THEN RAISE EXCEPTION 'Application is not pending'; END IF;
  IF v_request.request_status_key <> 'gig_request_status.open' OR v_request.accepted_count >= v_request.capacity THEN RAISE EXCEPTION 'Gig request is not available'; END IF;
  UPDATE gig.gig_request SET accepted_count=accepted_count+1, updated_at=now() WHERE id=v_request.id;
  INSERT INTO gig.gig_assignment(tenant_id,gig_application_id,gig_worker_profile_id,gig_request_id,start_at,end_at)
   VALUES(v_app.tenant_id,v_app.id,v_app.gig_worker_profile_id,v_request.id,v_request.start_at,v_request.end_at) RETURNING id INTO v_assignment_id;
  UPDATE gig.gig_application SET application_status_key='gig_application_status.accepted', reviewed_at=now(), reviewed_by=p_reviewer_id WHERE id=v_app.id;
  RETURN v_assignment_id;
END $$;

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V004', 'V004__gig_marketplace.sql', '5c9f8ffb95433dfcf0869864bd107f9778fc9904f62457987939fb103bfd36c2');
COMMIT;

-- V005__billing_licensing_devices.sql | sha256=d069fc9033db67b27884f003e03914cbfc8a655ca9b6130100c219078e371337
BEGIN;
CREATE TABLE billing.wallet (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    owner_organisation_id uuid, currency_code char(3) NOT NULL REFERENCES master.currency(currency_code), wallet_status_key text NOT NULL DEFAULT 'wallet_status.active' REFERENCES master.lookup_value(lookup_key),
    available_balance numeric(16,2) NOT NULL DEFAULT 0 CHECK(available_balance >= 0), created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY(owner_organisation_id,tenant_id) REFERENCES organisation.organisation(id,tenant_id) ON DELETE RESTRICT,
    UNIQUE(tenant_id,currency_code), UNIQUE(id,tenant_id)
);
CREATE TABLE billing.wallet_ledger_entry (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), wallet_id uuid NOT NULL REFERENCES billing.wallet(id) ON DELETE RESTRICT,
    entry_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key), amount numeric(16,2) NOT NULL CHECK(amount <> 0),
    balance_after numeric(16,2) NOT NULL CHECK(balance_after >= 0), idempotency_key varchar(160) NOT NULL,
    request_hash char(64) NOT NULL CHECK(request_hash ~ '^[0-9a-f]{64}$'), reference_type varchar(80), reference_id varchar(180), reversal_of_id uuid REFERENCES billing.wallet_ledger_entry(id),
    created_at timestamptz NOT NULL DEFAULT now(), created_by uuid REFERENCES identity.user_account(id),
    UNIQUE(wallet_id,idempotency_key), UNIQUE(id,wallet_id)
);
CREATE INDEX idx_wallet_ledger_time ON billing.wallet_ledger_entry(wallet_id,created_at DESC);
CREATE OR REPLACE FUNCTION billing.debit_wallet(p_wallet_id uuid,p_amount numeric,p_idempotency_key text,p_request_hash text,p_actor_id uuid,p_reference_type text DEFAULT NULL,p_reference_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,billing,master,identity AS $$
DECLARE v_wallet billing.wallet%ROWTYPE; v_entry uuid; v_existing billing.wallet_ledger_entry%ROWTYPE;
BEGIN
 IF p_amount <= 0 THEN RAISE EXCEPTION 'Debit amount must be positive'; END IF;
 SELECT * INTO v_wallet FROM billing.wallet WHERE id=p_wallet_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Wallet not found' USING ERRCODE='P0002'; END IF;
 SELECT * INTO v_existing FROM billing.wallet_ledger_entry WHERE wallet_id=p_wallet_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
   IF v_existing.request_hash <> p_request_hash THEN RAISE EXCEPTION 'Idempotency key reused with different request'; END IF;
   RETURN v_existing.id;
 END IF;
 IF v_wallet.wallet_status_key <> 'wallet_status.active' OR v_wallet.available_balance < p_amount THEN RAISE EXCEPTION 'Wallet unavailable or insufficient balance'; END IF;
 UPDATE billing.wallet SET available_balance=available_balance-p_amount,updated_at=now() WHERE id=p_wallet_id;
 INSERT INTO billing.wallet_ledger_entry(wallet_id,entry_type_key,amount,balance_after,idempotency_key,request_hash,reference_type,reference_id,created_by)
 VALUES(p_wallet_id,'wallet_entry_type.debit',-p_amount,v_wallet.available_balance-p_amount,p_idempotency_key,p_request_hash,p_reference_type,p_reference_id,p_actor_id)
 RETURNING id INTO v_entry;
 RETURN v_entry;
END $$;

CREATE TABLE billing.subscription_plan (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), plan_code varchar(60) NOT NULL UNIQUE, plan_name varchar(120) NOT NULL,
    monthly_price numeric(14,2) NOT NULL CHECK(monthly_price >= 0), currency_code char(3) NOT NULL REFERENCES master.currency(currency_code),
    entitlements jsonb NOT NULL DEFAULT '{}'::jsonb, is_active boolean NOT NULL DEFAULT true
);
CREATE TABLE billing.payment_order (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    provider_code varchar(60) NOT NULL, provider_order_ref varchar(180), amount numeric(14,2) NOT NULL CHECK(amount > 0), currency_code char(3) NOT NULL REFERENCES master.currency(currency_code),
    payment_status_key text NOT NULL DEFAULT 'payment_status.created' REFERENCES master.lookup_value(lookup_key), idempotency_key varchar(160) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), UNIQUE(tenant_id,idempotency_key), UNIQUE(provider_code,provider_order_ref)
);
CREATE TABLE billing.invoice (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    invoice_number varchar(80) NOT NULL, invoice_status_key text NOT NULL DEFAULT 'invoice_status.issued' REFERENCES master.lookup_value(lookup_key),
    subtotal numeric(14,2) NOT NULL CHECK(subtotal >= 0), tax_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK(tax_amount >= 0), total_amount numeric(14,2) NOT NULL CHECK(total_amount >= 0),
    currency_code char(3) NOT NULL REFERENCES master.currency(currency_code), issued_at timestamptz NOT NULL DEFAULT now(), due_at timestamptz, UNIQUE(tenant_id,invoice_number)
);
CREATE TABLE billing.refund (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), payment_order_id uuid NOT NULL REFERENCES billing.payment_order(id) ON DELETE RESTRICT,
    amount numeric(14,2) NOT NULL CHECK(amount > 0), currency_code char(3) NOT NULL REFERENCES master.currency(currency_code),
    refund_status_key text NOT NULL DEFAULT 'refund_status.requested' REFERENCES master.lookup_value(lookup_key), provider_ref varchar(180), created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE licensing.licence (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    plan_id uuid NOT NULL REFERENCES billing.subscription_plan(id) ON DELETE RESTRICT,
    licence_status_key text NOT NULL DEFAULT 'licence_status.active' REFERENCES master.lookup_value(lookup_key),
    maximum_users integer NOT NULL CHECK(maximum_users > 0), maximum_devices_per_user integer NOT NULL DEFAULT 2 CHECK(maximum_devices_per_user > 0),
    created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(id,tenant_id)
);
CREATE TABLE licensing.subscription_period (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), licence_id uuid NOT NULL REFERENCES licensing.licence(id) ON DELETE RESTRICT,
    period_start timestamptz NOT NULL, period_end timestamptz NOT NULL,
    period_status_key text NOT NULL DEFAULT 'subscription_period_status.active' REFERENCES master.lookup_value(lookup_key),
    CHECK(period_end > period_start)
);
ALTER TABLE licensing.subscription_period ADD CONSTRAINT ex_subscription_period_no_overlap
 EXCLUDE USING gist(licence_id WITH =, tstzrange(period_start,period_end,'[)') WITH &&)
 WHERE(period_status_key='subscription_period_status.active');
CREATE TABLE licensing.seat_allocation (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    licence_id uuid NOT NULL, user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    allocated_at timestamptz NOT NULL DEFAULT now(), released_at timestamptz, allocated_by uuid REFERENCES identity.user_account(id),
    FOREIGN KEY(licence_id,tenant_id) REFERENCES licensing.licence(id,tenant_id) ON DELETE RESTRICT,
    FOREIGN KEY(tenant_id,user_account_id) REFERENCES tenant.tenant_membership(tenant_id,user_account_id) ON DELETE RESTRICT,
    CHECK(released_at IS NULL OR released_at >= allocated_at)
);
CREATE UNIQUE INDEX uq_seat_allocation_active_user ON licensing.seat_allocation(licence_id,user_account_id) WHERE released_at IS NULL;
CREATE INDEX idx_seat_allocation_licence_active ON licensing.seat_allocation(licence_id) WHERE released_at IS NULL;
CREATE OR REPLACE FUNCTION licensing.allocate_seat(p_licence_id uuid,p_tenant_id uuid,p_user_id uuid,p_actor_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,licensing,identity AS $$
DECLARE v_lic licensing.licence%ROWTYPE; v_count integer; v_id uuid;
BEGIN
 SELECT * INTO v_lic FROM licensing.licence WHERE id=p_licence_id AND tenant_id=p_tenant_id FOR UPDATE;
 IF NOT FOUND OR v_lic.licence_status_key <> 'licence_status.active' THEN RAISE EXCEPTION 'Active licence not found'; END IF;
 SELECT id INTO v_id FROM licensing.seat_allocation WHERE licence_id=p_licence_id AND user_account_id=p_user_id AND released_at IS NULL;
 IF FOUND THEN RETURN v_id; END IF;
 SELECT count(*) INTO v_count FROM licensing.seat_allocation WHERE licence_id=p_licence_id AND released_at IS NULL;
 IF v_count >= v_lic.maximum_users THEN RAISE EXCEPTION 'Licence seat limit reached'; END IF;
 INSERT INTO licensing.seat_allocation(tenant_id,licence_id,user_account_id,allocated_by) VALUES(p_tenant_id,p_licence_id,p_user_id,p_actor_id) RETURNING id INTO v_id;
 RETURN v_id;
END $$;

CREATE TABLE licensing.registered_device (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    device_fingerprint_hash char(64) NOT NULL, device_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    device_name varchar(160), first_seen_at timestamptz NOT NULL DEFAULT now(), last_seen_at timestamptz NOT NULL DEFAULT now(), revoked_at timestamptz,
    UNIQUE(user_account_id,device_fingerprint_hash)
);
CREATE TABLE licensing.user_session (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    registered_device_id uuid NOT NULL REFERENCES licensing.registered_device(id) ON DELETE RESTRICT,
    tenant_id uuid REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    started_at timestamptz NOT NULL DEFAULT now(), last_activity_at timestamptz NOT NULL DEFAULT now(), ended_at timestamptz,
    end_reason_key text REFERENCES master.lookup_value(lookup_key), ip_address inet, user_agent varchar(500)
);
CREATE INDEX idx_user_session_active ON licensing.user_session(user_account_id,registered_device_id) WHERE ended_at IS NULL;
-- Backend should lock the active licence row, count unique active devices for this user, enforce max_devices_per_user,
-- and insert/update session in one transaction. Do not allow clients to write sessions directly.

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V005', 'V005__billing_licensing_devices.sql', 'd069fc9033db67b27884f003e03914cbfc8a655ca9b6130100c219078e371337');
COMMIT;

-- V006__communications_integrations_support_analytics.sql | sha256=451304cc3d635e38ea78656d399c4a1fcd1d5bf6c63d05b4e91eb80a6b106068
BEGIN;
CREATE TABLE communication.notification_preference (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    notification_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key), channel_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    is_enabled boolean NOT NULL DEFAULT true, updated_at timestamptz NOT NULL DEFAULT now(), UNIQUE(user_account_id,notification_type_key,channel_key)
);
CREATE TABLE communication.notification_delivery (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    notification_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key), channel_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    delivery_status_key text NOT NULL DEFAULT 'notification_delivery_status.queued' REFERENCES master.lookup_value(lookup_key),
    provider_code varchar(80), provider_message_ref varchar(180), template_key varchar(120),
    payload_metadata jsonb NOT NULL DEFAULT '{}'::jsonb, queued_at timestamptz NOT NULL DEFAULT now(), sent_at timestamptz, delivered_at timestamptz,
    failed_at timestamptz, failure_code varchar(120), retain_until timestamptz
);
CREATE INDEX idx_notification_delivery_user_time ON communication.notification_delivery(user_account_id,queued_at DESC);
CREATE INDEX idx_notification_delivery_queue ON communication.notification_delivery(delivery_status_key,queued_at) WHERE delivery_status_key IN ('notification_delivery_status.queued');

CREATE TABLE integration.outbox_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, aggregate_type varchar(100) NOT NULL, aggregate_id varchar(180) NOT NULL,
    event_type varchar(120) NOT NULL, idempotency_key varchar(180) NOT NULL UNIQUE, payload jsonb NOT NULL,
    outbox_status_key text NOT NULL DEFAULT 'outbox_status.pending' REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(), available_at timestamptz NOT NULL DEFAULT now(),
    attempt_count integer NOT NULL DEFAULT 0 CHECK(attempt_count >= 0), locked_at timestamptz, processed_at timestamptz, last_error varchar(1000)
);
CREATE INDEX idx_outbox_poll ON integration.outbox_event(outbox_status_key,available_at,id) WHERE outbox_status_key IN ('outbox_status.pending','outbox_status.retry');
CREATE TABLE integration.inbox_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, provider_code varchar(80) NOT NULL, provider_event_id varchar(180) NOT NULL,
    event_type varchar(120) NOT NULL, payload_hash char(64) NOT NULL, payload jsonb NOT NULL,
    inbox_status_key text NOT NULL DEFAULT 'inbox_status.received' REFERENCES master.lookup_value(lookup_key),
    received_at timestamptz NOT NULL DEFAULT now(), processed_at timestamptz, last_error varchar(1000),
    UNIQUE(provider_code,provider_event_id)
);
CREATE INDEX idx_inbox_status_time ON integration.inbox_event(inbox_status_key,received_at);

CREATE TABLE support.support_ticket (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    requester_user_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    subject varchar(200) NOT NULL, description text NOT NULL,
    ticket_status_key text NOT NULL DEFAULT 'ticket_status.open' REFERENCES master.lookup_value(lookup_key),
    priority_key text NOT NULL DEFAULT 'support_priority.normal' REFERENCES master.lookup_value(lookup_key),
    assigned_to_user_id uuid REFERENCES identity.user_account(id), created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), resolved_at timestamptz
);
CREATE INDEX idx_support_ticket_tenant_status ON support.support_ticket(tenant_id,ticket_status_key,created_at DESC);
CREATE TABLE support.faq_article (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), article_key varchar(120) NOT NULL UNIQUE, language_code varchar(15) NOT NULL DEFAULT 'en',
    title varchar(240) NOT NULL, body_markdown text NOT NULL, is_published boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);

-- Security-invoker views ensure underlying table privileges and RLS remain relevant for the querying role (PostgreSQL 15+).
CREATE VIEW analytics.v_application_pipeline WITH (security_invoker=true) AS
SELECT a.tenant_id, a.job_requirement_id, j.title, a.application_status_key, count(*) AS application_count,
       min(a.submitted_at) AS first_application_at, max(a.submitted_at) AS latest_application_at
FROM recruitment.application a JOIN recruitment.job_requirement j ON j.id=a.job_requirement_id
GROUP BY a.tenant_id,a.job_requirement_id,j.title,a.application_status_key;
CREATE VIEW analytics.v_job_funnel WITH (security_invoker=true) AS
SELECT tenant_id, job_requirement_id,
       count(*) AS total_applications,
       count(*) FILTER(WHERE application_status_key='application_status.shortlisted') AS shortlisted,
       count(*) FILTER(WHERE application_status_key='application_status.interview') AS interviews,
       count(*) FILTER(WHERE application_status_key='application_status.offered') AS offers,
       count(*) FILTER(WHERE application_status_key='application_status.joined') AS joined
FROM recruitment.application GROUP BY tenant_id,job_requirement_id;
CREATE VIEW analytics.v_gig_request_capacity WITH (security_invoker=true) AS
SELECT tenant_id,id AS gig_request_id,title,capacity,accepted_count,(capacity-accepted_count) AS remaining_capacity,
       request_status_key,start_at,end_at FROM gig.gig_request;

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V006', 'V006__communications_integrations_support_analytics.sql', '451304cc3d635e38ea78656d399c4a1fcd1d5bf6c63d05b4e91eb80a6b106068');
COMMIT;

-- V007__security_context_and_rls.sql | sha256=bd5e456b922924ad553b0b4133bafc95c651837c9f9832f05db449ac387d6320
BEGIN;
-- This migration establishes a trusted backend context contract. GUC values are NOT authentication.
-- The API must authenticate the token, resolve user+tenant membership server-side, then set context per transaction.
CREATE OR REPLACE FUNCTION security.current_user_id() RETURNS uuid
LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('app.user_id',true),'')::uuid $$;
CREATE OR REPLACE FUNCTION security.current_tenant_id() RETURNS uuid
LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('app.tenant_id',true),'')::uuid $$;

-- Narrow SECURITY DEFINER functions avoid recursive RLS when policies check membership/roles.
-- Ensure the migration/table owner is a non-login owner role; app runtime role must not own tables or be BYPASSRLS.
CREATE OR REPLACE FUNCTION security.is_tenant_member(p_tenant_id uuid,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,tenant,master AS $$
 SELECT EXISTS (SELECT 1 FROM tenant.tenant_membership m
  WHERE m.tenant_id=p_tenant_id AND m.user_account_id=p_user_id
    AND m.membership_status_key='membership_status.active' AND m.ended_at IS NULL)
$$;
CREATE OR REPLACE FUNCTION security.has_tenant_role(p_tenant_id uuid,p_role_code text,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,tenant,security AS $$
 SELECT EXISTS (
  SELECT 1 FROM tenant.tenant_role_grant g JOIN security.role_definition r ON r.id=g.role_definition_id
  WHERE g.tenant_id=p_tenant_id AND g.user_account_id=p_user_id AND g.revoked_at IS NULL AND r.role_code=p_role_code
 )
$$;
CREATE OR REPLACE FUNCTION security.is_assigned_job_member(p_job_id uuid,p_tenant_id uuid,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,recruitment AS $$
 SELECT EXISTS(SELECT 1 FROM recruitment.job_team_member m WHERE m.job_requirement_id=p_job_id
  AND m.tenant_id=p_tenant_id AND m.user_account_id=p_user_id AND m.revoked_at IS NULL)
$$;
CREATE OR REPLACE FUNCTION security.has_candidate_grant(p_candidate_id uuid,p_tenant_id uuid,p_purpose text DEFAULT NULL)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,profile AS $$
 SELECT EXISTS(SELECT 1 FROM profile.candidate_access_grant g WHERE g.candidate_profile_id=p_candidate_id
  AND g.tenant_id=p_tenant_id AND g.revoked_at IS NULL AND (g.expires_at IS NULL OR g.expires_at>now())
  AND (p_purpose IS NULL OR g.purpose_key=p_purpose))
$$;
CREATE OR REPLACE FUNCTION security.is_blocked_from_candidate(p_candidate_id uuid,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,profile,organisation AS $$
 SELECT EXISTS(
   SELECT 1 FROM profile.blocked_party b
   LEFT JOIN organisation.organisation_membership om ON om.organisation_id=b.blocked_organisation_id
   WHERE b.candidate_profile_id=p_candidate_id AND b.revoked_at IS NULL
     AND (b.blocked_user_account_id=p_user_id OR (om.user_account_id=p_user_id AND om.membership_status_key='membership_status.active'))
 )
$$;

CREATE OR REPLACE FUNCTION security.set_request_context(p_user_id uuid,p_tenant_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,security AS $$
BEGIN
 IF p_user_id IS NULL THEN RAISE EXCEPTION 'Authenticated user context is required'; END IF;
 IF p_tenant_id IS NOT NULL AND NOT security.is_tenant_member(p_tenant_id,p_user_id)
    AND NOT EXISTS(SELECT 1 FROM security.platform_role_grant pg JOIN security.role_definition rd ON rd.id=pg.role_definition_id
                   WHERE pg.user_account_id=p_user_id AND pg.revoked_at IS NULL AND rd.role_code='platform_admin')
 THEN RAISE EXCEPTION 'User is not a member of the requested tenant'; END IF;
 PERFORM set_config('app.user_id',p_user_id::text,true);
 PERFORM set_config('app.tenant_id',coalesce(p_tenant_id::text,''),true);
END $$;

-- Core workspace RLS. Global identity/profile records have deliberately narrower policies.
ALTER TABLE tenant.tenant ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_read_member ON tenant.tenant FOR SELECT
 USING(id=security.current_tenant_id() AND security.is_tenant_member(id));
CREATE POLICY tenant_admin_update ON tenant.tenant FOR UPDATE
 USING(id=security.current_tenant_id() AND security.has_tenant_role(id,'tenant_admin'))
 WITH CHECK(id=security.current_tenant_id() AND security.has_tenant_role(id,'tenant_admin'));

ALTER TABLE tenant.tenant_membership ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_membership_read ON tenant.tenant_membership FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (user_account_id=security.current_user_id() OR security.has_tenant_role(tenant_id,'tenant_admin')));
CREATE POLICY tenant_membership_admin_write ON tenant.tenant_membership FOR ALL
 USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'))
 WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));

ALTER TABLE tenant.tenant_role_grant ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_role_grant_read ON tenant.tenant_role_grant FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (user_account_id=security.current_user_id() OR security.has_tenant_role(tenant_id,'tenant_admin')));
CREATE POLICY tenant_role_grant_admin_write ON tenant.tenant_role_grant FOR ALL
 USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'))
 WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));

ALTER TABLE organisation.organisation ENABLE ROW LEVEL SECURITY;
CREATE POLICY organisation_tenant_access ON organisation.organisation FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
CREATE POLICY organisation_admin_write ON organisation.organisation FOR ALL
 USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'))
 WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));

ALTER TABLE organisation.organisation_membership ENABLE ROW LEVEL SECURITY;
CREATE POLICY organisation_membership_read ON organisation.organisation_membership FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (user_account_id=security.current_user_id() OR security.has_tenant_role(tenant_id,'tenant_admin')));
CREATE POLICY organisation_membership_admin_write ON organisation.organisation_membership FOR ALL
 USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'))
 WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));

ALTER TABLE recruitment.job_requirement ENABLE ROW LEVEL SECURITY;
CREATE POLICY job_read_scope ON recruitment.job_requirement FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (
   security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')
   OR security.is_assigned_job_member(id,tenant_id)
 ));
CREATE POLICY job_write_scope ON recruitment.job_requirement FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));

ALTER TABLE recruitment.job_team_member ENABLE ROW LEVEL SECURITY;
CREATE POLICY job_team_read_scope ON recruitment.job_team_member FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (user_account_id=security.current_user_id() OR security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
CREATE POLICY job_team_admin_write ON recruitment.job_team_member FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));

ALTER TABLE recruitment.application ENABLE ROW LEVEL SECURITY;
CREATE POLICY application_read_scope ON recruitment.application FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (
   candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
   OR security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')
   OR security.is_assigned_job_member(job_requirement_id,tenant_id)
   OR EXISTS(SELECT 1 FROM recruitment.application_visibility_grant vg WHERE vg.application_id=id AND vg.tenant_id=security.current_tenant_id()
      AND vg.revoked_at IS NULL AND (vg.expires_at IS NULL OR vg.expires_at>now()))
 ));
CREATE POLICY application_candidate_insert ON recruitment.application FOR INSERT
 WITH CHECK(candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
   AND tenant_id=security.current_tenant_id());
CREATE POLICY application_employer_update ON recruitment.application FOR UPDATE
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin') OR security.is_assigned_job_member(job_requirement_id,tenant_id)))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin') OR security.is_assigned_job_member(job_requirement_id,tenant_id)));

ALTER TABLE profile.candidate_profile ENABLE ROW LEVEL SECURITY;
CREATE POLICY candidate_self_read ON profile.candidate_profile FOR SELECT
 USING(user_account_id=security.current_user_id());
CREATE POLICY candidate_tenant_grant_read ON profile.candidate_profile FOR SELECT
 USING(security.has_candidate_grant(id,security.current_tenant_id()) AND NOT security.is_blocked_from_candidate(id));
CREATE POLICY candidate_self_update ON profile.candidate_profile FOR UPDATE
 USING(user_account_id=security.current_user_id()) WITH CHECK(user_account_id=security.current_user_id());

ALTER TABLE profile.candidate_contact ENABLE ROW LEVEL SECURITY;
CREATE POLICY candidate_contact_self_or_grant ON profile.candidate_contact FOR SELECT
 USING(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id())
 OR (visibility_key='visibility.granted' AND security.has_candidate_grant(candidate_profile_id,security.current_tenant_id()) AND NOT security.is_blocked_from_candidate(candidate_profile_id)));
CREATE POLICY candidate_contact_self_write ON profile.candidate_contact FOR ALL
 USING(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id()))
 WITH CHECK(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id()));

-- RLS on gig, wallet, licence, sourcing is tenant-scoped in this MVP; specific consultant acceptance and
-- candidate-block checks must also be enforced by API/service functions before exposing candidate PII.
ALTER TABLE gig.gig_request ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_request_tenant_read ON gig.gig_request FOR SELECT USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
CREATE POLICY gig_request_tenant_write ON gig.gig_request FOR ALL USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin')) WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));
ALTER TABLE gig.gig_application ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_application_tenant_scope ON gig.gig_application FOR ALL USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id)) WITH CHECK(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
ALTER TABLE billing.wallet ENABLE ROW LEVEL SECURITY;
CREATE POLICY wallet_tenant_admin ON billing.wallet FOR ALL USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin')) WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));
ALTER TABLE licensing.licence ENABLE ROW LEVEL SECURITY;
CREATE POLICY licence_tenant_admin ON licensing.licence FOR ALL USING(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin')) WITH CHECK(tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin'));

-- RLS is not granted by enabling it: grant least-privilege table/function permissions separately.
-- The runtime role must not own tables, must not be superuser/BYPASSRLS, and must not be exposed to browsers.

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V007', 'V007__security_context_and_rls.sql', 'bd5e456b922924ad553b0b4133bafc95c651837c9f9832f05db449ac387d6320');
COMMIT;

-- V008__reference_data_and_roles.sql | sha256=b50ef771e51f6ac5784f0001a225b84778c71153d8bd84336255dc3a3a7b276a
BEGIN;
INSERT INTO master.lookup_value(lookup_key,domain_code,code,sort_order) VALUES
('account_status.active','account_status','active',1),('account_status.pending','account_status','pending',2),('account_status.suspended','account_status','suspended',3),
('tenant_type.university','tenant_type','university',1),('tenant_type.employer','tenant_type','employer',2),('tenant_type.agency','tenant_type','agency',3),('tenant_type.platform_customer','tenant_type','platform_customer',4),
('tenant_status.active','tenant_status','active',1),('tenant_status.suspended','tenant_status','suspended',2),
('membership_status.active','membership_status','active',1),('membership_status.invited','membership_status','invited',2),('membership_status.suspended','membership_status','suspended',3),
('organisation_type.employer','organisation_type','employer',1),('organisation_type.client','organisation_type','client',2),('organisation_type.agency','organisation_type','agency',3),('organisation_type.university','organisation_type','university',4),
('verification_status.pending','verification_status','pending',1),('verification_status.verified','verification_status','verified',2),('verification_status.rejected','verification_status','rejected',3),
('organisation_role.owner','organisation_role','owner',1),('organisation_role.admin','organisation_role','admin',2),('organisation_role.recruiter','organisation_role','recruiter',3),('organisation_role.billing_admin','organisation_role','billing_admin',4),
('profile_visibility.private','profile_visibility','private',1),('profile_visibility.discoverable','profile_visibility','discoverable',2),('profile_visibility.public','profile_visibility','public',3),
('profile_status.active','profile_status','active',1),('profile_status.inactive','profile_status','inactive',2),
('contact_type.email','contact_type','email',1),('contact_type.phone','contact_type','phone',2),('contact_type.portfolio','contact_type','portfolio',3),
('visibility.private','visibility','private',1),('visibility.granted','visibility','granted',2),
('qualification.high_school','qualification','high_school',1),('qualification.diploma','qualification','diploma',2),('qualification.bachelors','qualification','bachelors',3),('qualification.masters','qualification','masters',4),('qualification.phd','qualification','phd',5),
('employment_type.permanent','employment_type','permanent',1),('employment_type.contract','employment_type','contract',2),('employment_type.internship','employment_type','internship',3),('employment_type.apprenticeship','employment_type','apprenticeship',4),('employment_type.temporary','employment_type','temporary',5),
('proficiency.beginner','proficiency','beginner',1),('proficiency.working','proficiency','working',2),('proficiency.advanced','proficiency','advanced',3),('proficiency.expert','proficiency','expert',4),
('document_status.quarantined','document_status','quarantined',1),('document_status.clean','document_status','clean',2),('document_status.rejected','document_status','rejected',3),
('affiliation_type.student','affiliation_type','student',1),('affiliation_type.alumni','affiliation_type','alumni',2),('affiliation_type.member','affiliation_type','member',3),
('affiliation_status.active','affiliation_status','active',1),('affiliation_status.completed','affiliation_status','completed',2),('affiliation_status.withdrawn','affiliation_status','withdrawn',3),
('grant_purpose.placement_support','grant_purpose','placement_support',1),('grant_purpose.sourcing','grant_purpose','sourcing',2),('grant_purpose.job_application','grant_purpose','job_application',3),('grant_purpose.profile_download','grant_purpose','profile_download',4),
('block_reason.spam','block_reason','spam',1),('block_reason.unwanted_contact','block_reason','unwanted_contact',2),('block_reason.conflict_of_interest','block_reason','conflict_of_interest',3),('block_reason.other','block_reason','other',4),
('job_category.general_staffing','job_category','general_staffing',1),('job_category.professional_staffing','job_category','professional_staffing',2),('job_category.permanent','job_category','permanent',3),('job_category.apprentice','job_category','apprentice',4),('job_category.campus_fresher','job_category','campus_fresher',5),('job_category.managed_remote','job_category','managed_remote',6),
('work_arrangement.onsite','work_arrangement','onsite',1),('work_arrangement.hybrid','work_arrangement','hybrid',2),('work_arrangement.remote','work_arrangement','remote',3),
('job_status.draft','job_status','draft',1),('job_status.published','job_status','published',2),('job_status.paused','job_status','paused',3),('job_status.closed','job_status','closed',4),('job_status.filled','job_status','filled',5),
('seniority.entry','seniority','entry',1),('seniority.junior','seniority','junior',2),('seniority.mid','seniority','mid',3),('seniority.senior','seniority','senior',4),('seniority.lead','seniority','lead',5),
('salary_period.hour','salary_period','hour',1),('salary_period.day','salary_period','day',2),('salary_period.month','salary_period','month',3),('salary_period.year','salary_period','year',4),
('job_member_role.recruiter','job_member_role','recruiter',1),('job_member_role.hiring_manager','job_member_role','hiring_manager',2),('job_member_role.interviewer','job_member_role','interviewer',3),
('application_status.applied','application_status','applied',1),('application_status.screening','application_status','screening',2),('application_status.shortlisted','application_status','shortlisted',3),('application_status.interview','application_status','interview',4),('application_status.offered','application_status','offered',5),('application_status.joined','application_status','joined',6),('application_status.rejected','application_status','rejected',7),('application_status.withdrawn','application_status','withdrawn',8),
('application_source.direct','application_source','direct',1),('application_source.referral','application_source','referral',2),('application_source.recruiter','application_source','recruiter',3),('application_source.consultant','application_source','consultant',4),('application_source.campus','application_source','campus',5),
('question_type.text','question_type','text',1),('question_type.single_choice','question_type','single_choice',2),('question_type.multiple_choice','question_type','multiple_choice',3),('question_type.boolean','question_type','boolean',4),
('sourcing_request_status.open','sourcing_request_status','open',1),('sourcing_request_status.paused','sourcing_request_status','paused',2),('sourcing_request_status.closed','sourcing_request_status','closed',3),
('engagement_status.invited','engagement_status','invited',1),('engagement_status.accepted','engagement_status','accepted',2),('engagement_status.declined','engagement_status','declined',3),('engagement_status.revoked','engagement_status','revoked',4),
('sourced_candidate_status.submitted','sourced_candidate_status','submitted',1),('sourced_candidate_status.reviewing','sourced_candidate_status','reviewing',2),('sourced_candidate_status.accepted','sourced_candidate_status','accepted',3),('sourced_candidate_status.rejected','sourced_candidate_status','rejected',4),
('outreach_channel.email','outreach_channel','email',1),('outreach_channel.phone','outreach_channel','phone',2),('outreach_channel.platform','outreach_channel','platform',3),
('outreach_outcome.sent','outreach_outcome','sent',1),('outreach_outcome.replied','outreach_outcome','replied',2),('outreach_outcome.declined','outreach_outcome','declined',3),('outreach_outcome.bounced','outreach_outcome','bounced',4),
('gig_worker_status.active','gig_worker_status','active',1),('gig_worker_status.inactive','gig_worker_status','inactive',2),
('gig_service_category.software','gig_service_category','software',1),('gig_service_category.design','gig_service_category','design',2),('gig_service_category.operations','gig_service_category','operations',3),('gig_service_category.field_work','gig_service_category','field_work',4),('gig_service_category.other','gig_service_category','other',5),
('gig_rate_unit.hour','gig_rate_unit','hour',1),('gig_rate_unit.day','gig_rate_unit','day',2),('gig_rate_unit.fixed','gig_rate_unit','fixed',3),
('gig_availability_status.available','gig_availability_status','available',1),('gig_availability_status.unavailable','gig_availability_status','unavailable',2),
('gig_request_status.open','gig_request_status','open',1),('gig_request_status.paused','gig_request_status','paused',2),('gig_request_status.filled','gig_request_status','filled',3),('gig_request_status.cancelled','gig_request_status','cancelled',4),
('gig_pricing_type.fixed','gig_pricing_type','fixed',1),('gig_pricing_type.hourly','gig_pricing_type','hourly',2),('gig_pricing_type.daily','gig_pricing_type','daily',3),
('gig_application_status.applied','gig_application_status','applied',1),('gig_application_status.accepted','gig_application_status','accepted',2),('gig_application_status.rejected','gig_application_status','rejected',3),('gig_application_status.withdrawn','gig_application_status','withdrawn',4),
('gig_assignment_status.assigned','gig_assignment_status','assigned',1),('gig_assignment_status.in_progress','gig_assignment_status','in_progress',2),('gig_assignment_status.completed','gig_assignment_status','completed',3),('gig_assignment_status.cancelled','gig_assignment_status','cancelled',4),
('gig_worker_list_type.favourite','gig_worker_list_type','favourite',1),('gig_worker_list_type.blacklist','gig_worker_list_type','blacklist',2),
('wallet_status.active','wallet_status','active',1),('wallet_status.frozen','wallet_status','frozen',2),
('wallet_entry_type.credit','wallet_entry_type','credit',1),('wallet_entry_type.debit','wallet_entry_type','debit',2),('wallet_entry_type.refund','wallet_entry_type','refund',3),('wallet_entry_type.adjustment','wallet_entry_type','adjustment',4),
('payment_status.created','payment_status','created',1),('payment_status.pending','payment_status','pending',2),('payment_status.succeeded','payment_status','succeeded',3),('payment_status.failed','payment_status','failed',4),('payment_status.cancelled','payment_status','cancelled',5),
('invoice_status.issued','invoice_status','issued',1),('invoice_status.paid','invoice_status','paid',2),('invoice_status.void','invoice_status','void',3),
('refund_status.requested','refund_status','requested',1),('refund_status.processed','refund_status','processed',2),('refund_status.failed','refund_status','failed',3),
('licence_status.active','licence_status','active',1),('licence_status.suspended','licence_status','suspended',2),('licence_status.expired','licence_status','expired',3),
('subscription_period_status.active','subscription_period_status','active',1),('subscription_period_status.ended','subscription_period_status','ended',2),('subscription_period_status.cancelled','subscription_period_status','cancelled',3),
('device_type.desktop','device_type','desktop',1),('device_type.mobile','device_type','mobile',2),('device_type.tablet','device_type','tablet',3),('device_type.other','device_type','other',4),
('session_end_reason.logout','session_end_reason','logout',1),('session_end_reason.expired','session_end_reason','expired',2),('session_end_reason.revoked','session_end_reason','revoked',3),('session_end_reason.device_replaced','session_end_reason','device_replaced',4),
('notification_type.application_update','notification_type','application_update',1),('notification_type.job_alert','notification_type','job_alert',2),('notification_type.gig_update','notification_type','gig_update',3),('notification_type.billing','notification_type','billing',4),
('notification_channel.email','notification_channel','email',1),('notification_channel.sms','notification_channel','sms',2),('notification_channel.push','notification_channel','push',3),('notification_channel.in_app','notification_channel','in_app',4),
('notification_delivery_status.queued','notification_delivery_status','queued',1),('notification_delivery_status.sent','notification_delivery_status','sent',2),('notification_delivery_status.delivered','notification_delivery_status','delivered',3),('notification_delivery_status.failed','notification_delivery_status','failed',4),
('outbox_status.pending','outbox_status','pending',1),('outbox_status.retry','outbox_status','retry',2),('outbox_status.processing','outbox_status','processing',3),('outbox_status.processed','outbox_status','processed',4),('outbox_status.dead_letter','outbox_status','dead_letter',5),
('inbox_status.received','inbox_status','received',1),('inbox_status.processing','inbox_status','processing',2),('inbox_status.processed','inbox_status','processed',3),('inbox_status.failed','inbox_status','failed',4),
('ticket_status.open','ticket_status','open',1),('ticket_status.in_progress','ticket_status','in_progress',2),('ticket_status.resolved','ticket_status','resolved',3),('ticket_status.closed','ticket_status','closed',4),
('support_priority.low','support_priority','low',1),('support_priority.normal','support_priority','normal',2),('support_priority.high','support_priority','high',3),('support_priority.urgent','support_priority','urgent',4),
('profile_access_type.view','profile_access_type','view',1),('profile_access_type.download','profile_access_type','download',2)
ON CONFLICT(lookup_key) DO NOTHING;

INSERT INTO master.lookup_translation(lookup_key,language_code,display_name)
SELECT lookup_key,'en',initcap(replace(code,'_',' ')) FROM master.lookup_value
ON CONFLICT(lookup_key,language_code) DO NOTHING;

INSERT INTO master.currency(currency_code,currency_name,minor_unit) VALUES
('INR','Indian Rupee',2),('USD','US Dollar',2),('GBP','Pound Sterling',2),('SGD','Singapore Dollar',2),('CAD','Canadian Dollar',2),('AUD','Australian Dollar',2)
ON CONFLICT(currency_code) DO NOTHING;

INSERT INTO master.country(country_code,country_name,default_currency_code) VALUES
('IN','India','INR'),('US','United States','USD'),('GB','United Kingdom','GBP'),('SG','Singapore','SGD'),('CA','Canada','CAD'),('AU','Australia','AUD')
ON CONFLICT(country_code) DO NOTHING;
INSERT INTO master.skill(skill_code,canonical_name,category_code) VALUES
('python','Python','programming'),('sql','SQL','database'),('postgresql','PostgreSQL','database'),('java','Java','programming'),('cpp','C++','programming'),('communication','Communication','soft_skill'),('machine_learning','Machine Learning','ai_ml'),('react','React','frontend'),('linux','Linux','systems'),('docker','Docker','devops')
ON CONFLICT(skill_code) DO NOTHING;

INSERT INTO security.role_definition(role_code,role_name,scope_code,description) VALUES
('platform_admin','Platform administrator','platform','Cross-tenant platform operations with audited break-glass access.'),
('tenant_admin','Tenant administrator','tenant','Tenant configuration and membership administration.'),
('employer_admin','Employer administrator','tenant','Manage employer workspace, jobs, and assigned team.'),
('recruiter','Recruiter','resource','Operate on explicitly assigned job requirements.'),
('consultant','Consultant','resource','Source candidates only after an accepted engagement.'),
('placement_officer','Placement officer','tenant','University placement workflow with granted candidate/application visibility.'),
('candidate','Candidate','self','Own profile, applications, consent, and blocks.'),
('gig_worker','Gig worker','self','Separate gig profile and gig application workflow.'),
('billing_admin','Billing administrator','tenant','Manage plans, payments, invoices, wallet and seats.')
ON CONFLICT(role_code) DO NOTHING;

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V008', 'V008__reference_data_and_roles.sql', 'b50ef771e51f6ac5784f0001a225b84778c71153d8bd84336255dc3a3a7b276a');
COMMIT;

-- V009__extended_rls_policies.sql | sha256=a22914b657e1ca8ba167f6177df13e2adfeb32da6c446ca1556375c7f3a85264
BEGIN;
-- RLS extensions for child records and domains omitted from the first policy layer.
CREATE OR REPLACE FUNCTION security.owns_candidate_profile(p_candidate_id uuid,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,profile AS $$
 SELECT EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=p_candidate_id AND cp.user_account_id=p_user_id)
$$;

DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['candidate_education','candidate_experience','candidate_skill','candidate_language','candidate_project','resume_document','candidate_tenant_affiliation','candidate_access_grant','blocked_party'] LOOP
   EXECUTE format('ALTER TABLE profile.%I ENABLE ROW LEVEL SECURITY',t);
 END LOOP;
END $$;
CREATE POLICY candidate_education_self ON profile.candidate_education FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
CREATE POLICY candidate_experience_self ON profile.candidate_experience FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
CREATE POLICY candidate_skill_self ON profile.candidate_skill FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
CREATE POLICY candidate_language_self ON profile.candidate_language FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
CREATE POLICY candidate_project_self ON profile.candidate_project FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
CREATE POLICY resume_document_self ON profile.resume_document FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
CREATE POLICY candidate_affiliation_read ON profile.candidate_tenant_affiliation FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
CREATE POLICY candidate_affiliation_candidate_write ON profile.candidate_tenant_affiliation FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
CREATE POLICY candidate_grant_self_read ON profile.candidate_access_grant FOR SELECT
 USING(security.owns_candidate_profile(candidate_profile_id) OR (tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id)));
CREATE POLICY candidate_grant_candidate_write ON profile.candidate_access_grant FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
CREATE POLICY blocked_party_self ON profile.blocked_party FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));

ALTER TABLE organisation.organisation_location ENABLE ROW LEVEL SECURITY;
CREATE POLICY organisation_location_tenant ON organisation.organisation_location FOR ALL
 USING(EXISTS(SELECT 1 FROM organisation.organisation o WHERE o.id=organisation_id AND o.tenant_id=security.current_tenant_id()))
 WITH CHECK(EXISTS(SELECT 1 FROM organisation.organisation o WHERE o.id=organisation_id AND o.tenant_id=security.current_tenant_id()));

ALTER TABLE sourcing.sourcing_request ENABLE ROW LEVEL SECURITY;
CREATE POLICY sourcing_request_tenant ON sourcing.sourcing_request FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
CREATE POLICY sourcing_request_admin_write ON sourcing.sourcing_request FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
ALTER TABLE sourcing.consultant_engagement ENABLE ROW LEVEL SECURITY;
CREATE POLICY engagement_participant_read ON sourcing.consultant_engagement FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (consultant_user_id=security.current_user_id() OR security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
CREATE POLICY engagement_admin_write ON sourcing.consultant_engagement FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
ALTER TABLE sourcing.sourced_candidate ENABLE ROW LEVEL SECURITY;
CREATE POLICY sourced_candidate_accepted_engagement ON sourcing.sourced_candidate FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND EXISTS(
  SELECT 1 FROM sourcing.consultant_engagement e WHERE e.id=consultant_engagement_id
   AND e.tenant_id=sourced_candidate.tenant_id AND e.consultant_user_id=security.current_user_id()
   AND e.engagement_status_key='engagement_status.accepted' AND e.accepted_at IS NOT NULL
 ));
CREATE POLICY sourced_candidate_tenant_admin ON sourcing.sourced_candidate FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
CREATE POLICY sourced_candidate_consultant_insert ON sourcing.sourced_candidate FOR INSERT
 WITH CHECK(tenant_id=security.current_tenant_id() AND EXISTS(
  SELECT 1 FROM sourcing.consultant_engagement e WHERE e.id=consultant_engagement_id
   AND e.tenant_id=sourced_candidate.tenant_id AND e.consultant_user_id=security.current_user_id()
   AND e.engagement_status_key='engagement_status.accepted' AND e.accepted_at IS NOT NULL
 ));

ALTER TABLE gig.gig_assignment ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_assignment_tenant_scope ON gig.gig_assignment FOR ALL
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id))
 WITH CHECK(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
ALTER TABLE gig.worker_list_entry ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_worker_list_tenant_scope ON gig.worker_list_entry FOR ALL
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id))
 WITH CHECK(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
ALTER TABLE gig.gig_rating ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_rating_assignment_tenant_scope ON gig.gig_rating FOR SELECT
 USING(EXISTS(SELECT 1 FROM gig.gig_assignment ga WHERE ga.id=gig_assignment_id AND ga.tenant_id=security.current_tenant_id()));

ALTER TABLE billing.wallet_ledger_entry ENABLE ROW LEVEL SECURITY;
CREATE POLICY wallet_ledger_tenant_scope ON billing.wallet_ledger_entry FOR SELECT
 USING(EXISTS(SELECT 1 FROM billing.wallet w WHERE w.id=wallet_id AND w.tenant_id=security.current_tenant_id() AND security.has_tenant_role(w.tenant_id,'tenant_admin')));
ALTER TABLE billing.payment_order ENABLE ROW LEVEL SECURITY;
CREATE POLICY payment_order_tenant_scope ON billing.payment_order FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
ALTER TABLE billing.invoice ENABLE ROW LEVEL SECURITY;
CREATE POLICY invoice_tenant_scope ON billing.invoice FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
ALTER TABLE billing.refund ENABLE ROW LEVEL SECURITY;
CREATE POLICY refund_tenant_scope ON billing.refund FOR SELECT
 USING(EXISTS(SELECT 1 FROM billing.payment_order po WHERE po.id=payment_order_id AND po.tenant_id=security.current_tenant_id()));
ALTER TABLE licensing.seat_allocation ENABLE ROW LEVEL SECURITY;
CREATE POLICY seat_allocation_tenant_scope ON licensing.seat_allocation FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));
ALTER TABLE licensing.subscription_period ENABLE ROW LEVEL SECURITY;
CREATE POLICY subscription_period_tenant_scope ON licensing.subscription_period FOR SELECT
 USING(EXISTS(SELECT 1 FROM licensing.licence l WHERE l.id=licence_id AND l.tenant_id=security.current_tenant_id()));

-- No public or direct-browser grants are defined here. API authorization must also enforce field-level PII access,
-- the candidate's blocks, purpose limitation, accepted consultant status, and job assignment for every operation.
-- Candidate-authorised profile sections become visible for an active tenant grant; contact fields stay field-level private.
CREATE POLICY candidate_education_grant_read ON profile.candidate_education FOR SELECT
 USING(security.has_candidate_grant(candidate_profile_id,security.current_tenant_id()) AND NOT security.is_blocked_from_candidate(candidate_profile_id));
CREATE POLICY candidate_experience_grant_read ON profile.candidate_experience FOR SELECT
 USING(security.has_candidate_grant(candidate_profile_id,security.current_tenant_id()) AND NOT security.is_blocked_from_candidate(candidate_profile_id));
CREATE POLICY candidate_skill_grant_read ON profile.candidate_skill FOR SELECT
 USING(security.has_candidate_grant(candidate_profile_id,security.current_tenant_id()) AND NOT security.is_blocked_from_candidate(candidate_profile_id));
CREATE POLICY candidate_language_grant_read ON profile.candidate_language FOR SELECT
 USING(security.has_candidate_grant(candidate_profile_id,security.current_tenant_id()) AND NOT security.is_blocked_from_candidate(candidate_profile_id));
CREATE POLICY candidate_project_grant_read ON profile.candidate_project FOR SELECT
 USING(security.has_candidate_grant(candidate_profile_id,security.current_tenant_id()) AND NOT security.is_blocked_from_candidate(candidate_profile_id));
CREATE POLICY resume_document_grant_read ON profile.resume_document FOR SELECT
 USING(document_status_key='document_status.clean' AND security.has_candidate_grant(candidate_profile_id,security.current_tenant_id()) AND NOT security.is_blocked_from_candidate(candidate_profile_id));
CREATE POLICY candidate_affiliation_self_read ON profile.candidate_tenant_affiliation FOR SELECT
 USING(security.owns_candidate_profile(candidate_profile_id));

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V009', 'V009__extended_rls_policies.sql', 'a22914b657e1ca8ba167f6177df13e2adfeb32da6c446ca1556375c7f3a85264');
COMMIT;

-- V010__workflow_functions_and_audit_triggers.sql | sha256=f6c1d881c400a0297b49cc8adbe1e17ec2f09588c472eebca191658863df99d1
BEGIN;
-- Candidate accounts may apply across employer tenants without a tenant membership. Public job reads remain limited to published rows.
CREATE OR REPLACE FUNCTION security.is_candidate_account(p_user_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,profile AS $$
 SELECT EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.user_account_id=p_user_id AND cp.deleted_at IS NULL)
$$;
CREATE OR REPLACE FUNCTION security.set_request_context(p_user_id uuid,p_tenant_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,security AS $$
BEGIN
 IF p_user_id IS NULL THEN RAISE EXCEPTION 'Authenticated user context is required'; END IF;
 IF p_tenant_id IS NOT NULL AND NOT security.is_tenant_member(p_tenant_id,p_user_id)
    AND NOT security.is_candidate_account(p_user_id)
    AND NOT EXISTS(SELECT 1 FROM security.platform_role_grant pg JOIN security.role_definition rd ON rd.id=pg.role_definition_id
                   WHERE pg.user_account_id=p_user_id AND pg.revoked_at IS NULL AND rd.role_code='platform_admin')
 THEN RAISE EXCEPTION 'User is not authorised for requested tenant context'; END IF;
 PERFORM set_config('app.user_id',p_user_id::text,true);
 PERFORM set_config('app.tenant_id',coalesce(p_tenant_id::text,''),true);
END $$;

CREATE POLICY job_public_candidate_read ON recruitment.job_requirement FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND job_status_key='job_status.published' AND security.is_candidate_account(security.current_user_id()));

DROP POLICY application_candidate_insert ON recruitment.application;
CREATE POLICY application_candidate_insert ON recruitment.application FOR INSERT
 WITH CHECK(
  tenant_id=security.current_tenant_id()
  AND application_status_key='application_status.applied'
  AND candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
  AND EXISTS(SELECT 1 FROM recruitment.job_requirement j WHERE j.id=job_requirement_id AND j.tenant_id=tenant_id
      AND j.job_status_key='job_status.published' AND (j.application_deadline IS NULL OR j.application_deadline>=now())
      AND NOT EXISTS(SELECT 1 FROM profile.blocked_party b WHERE b.candidate_profile_id=application.candidate_profile_id
                      AND b.blocked_organisation_id=j.organisation_id AND b.revoked_at IS NULL))
 );

-- A candidate's application creates one active purpose-specific access grant per tenant, not one per application.
CREATE UNIQUE INDEX uq_candidate_access_grant_active_purpose ON profile.candidate_access_grant(candidate_profile_id,tenant_id,purpose_key) WHERE revoked_at IS NULL;
CREATE OR REPLACE FUNCTION recruitment.grant_application_profile_access()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,recruitment,profile AS $$
BEGIN
 INSERT INTO profile.candidate_access_grant(candidate_profile_id,tenant_id,purpose_key,granted_by)
 VALUES(NEW.candidate_profile_id,NEW.tenant_id,'grant_purpose.job_application',NEW.created_by)
 ON CONFLICT(candidate_profile_id,tenant_id,purpose_key) WHERE revoked_at IS NULL DO NOTHING;
 RETURN NEW;
END $$;
CREATE TRIGGER trg_application_profile_access AFTER INSERT ON recruitment.application
 FOR EACH ROW EXECUTE FUNCTION recruitment.grant_application_profile_access();

-- Application state transition control and append-only history.
CREATE OR REPLACE FUNCTION recruitment.validate_application_update()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,recruitment AS $$
BEGIN
 IF NEW.row_version <> OLD.row_version + 1 THEN RAISE EXCEPTION 'Stale application version: expected row_version %',OLD.row_version+1 USING ERRCODE='40001'; END IF;
 IF NEW.application_status_key <> OLD.application_status_key AND NOT (
   (OLD.application_status_key='application_status.applied' AND NEW.application_status_key IN ('application_status.screening','application_status.shortlisted','application_status.rejected','application_status.withdrawn')) OR
   (OLD.application_status_key='application_status.screening' AND NEW.application_status_key IN ('application_status.shortlisted','application_status.interview','application_status.rejected','application_status.withdrawn')) OR
   (OLD.application_status_key='application_status.shortlisted' AND NEW.application_status_key IN ('application_status.interview','application_status.rejected','application_status.withdrawn')) OR
   (OLD.application_status_key='application_status.interview' AND NEW.application_status_key IN ('application_status.offered','application_status.rejected','application_status.withdrawn')) OR
   (OLD.application_status_key='application_status.offered' AND NEW.application_status_key IN ('application_status.joined','application_status.rejected','application_status.withdrawn'))
 ) THEN RAISE EXCEPTION 'Invalid application status transition: % -> %',OLD.application_status_key,NEW.application_status_key; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER trg_application_validate_update BEFORE UPDATE ON recruitment.application
 FOR EACH ROW EXECUTE FUNCTION recruitment.validate_application_update();
CREATE OR REPLACE FUNCTION recruitment.record_application_status_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,recruitment AS $$
BEGIN
 IF TG_OP='INSERT' THEN
  INSERT INTO recruitment.application_status_event(application_id,previous_status_key,new_status_key,changed_by,note)
  VALUES(NEW.id,NULL,NEW.application_status_key,NEW.created_by,'Application submitted');
 ELSIF NEW.application_status_key IS DISTINCT FROM OLD.application_status_key THEN
  INSERT INTO recruitment.application_status_event(application_id,previous_status_key,new_status_key,changed_by)
  VALUES(NEW.id,OLD.application_status_key,NEW.application_status_key,NEW.updated_by);
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER trg_application_status_history AFTER INSERT OR UPDATE OF application_status_key ON recruitment.application
 FOR EACH ROW EXECUTE FUNCTION recruitment.record_application_status_event();

-- A verified payment provider callback should call this once; idempotency prevents duplicate wallet credits.
CREATE OR REPLACE FUNCTION billing.credit_wallet(p_wallet_id uuid,p_amount numeric,p_idempotency_key text,p_request_hash text,p_actor_id uuid,p_reference_type text DEFAULT NULL,p_reference_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,billing,master,identity AS $$
DECLARE v_wallet billing.wallet%ROWTYPE; v_entry uuid; v_existing billing.wallet_ledger_entry%ROWTYPE;
BEGIN
 IF p_amount <= 0 THEN RAISE EXCEPTION 'Credit amount must be positive'; END IF;
 SELECT * INTO v_wallet FROM billing.wallet WHERE id=p_wallet_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Wallet not found' USING ERRCODE='P0002'; END IF;
 SELECT * INTO v_existing FROM billing.wallet_ledger_entry WHERE wallet_id=p_wallet_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN IF v_existing.request_hash<>p_request_hash THEN RAISE EXCEPTION 'Idempotency key reused with different request'; END IF; RETURN v_existing.id; END IF;
 UPDATE billing.wallet SET available_balance=available_balance+p_amount,updated_at=now() WHERE id=p_wallet_id;
 INSERT INTO billing.wallet_ledger_entry(wallet_id,entry_type_key,amount,balance_after,idempotency_key,request_hash,reference_type,reference_id,created_by)
 VALUES(p_wallet_id,'wallet_entry_type.credit',p_amount,v_wallet.available_balance+p_amount,p_idempotency_key,p_request_hash,p_reference_type,p_reference_id,p_actor_id)
 RETURNING id INTO v_entry;
 RETURN v_entry;
END $$;

-- Device/session enforcement. The API supplies a one-way device fingerprint hash, never a raw hardware identifier.
CREATE OR REPLACE FUNCTION licensing.open_user_session(
 p_user_id uuid,p_tenant_id uuid,p_device_hash char(64),p_device_type_key text,p_device_name text,p_ip inet,p_user_agent text
) RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,licensing,identity,master AS $$
DECLARE v_lic licensing.licence%ROWTYPE; v_device uuid; v_session uuid; v_active_devices integer;
BEGIN
 IF p_tenant_id IS NOT NULL THEN
  SELECT l.* INTO v_lic FROM licensing.licence l
   WHERE l.tenant_id=p_tenant_id AND l.licence_status_key='licence_status.active'
   ORDER BY l.created_at DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No active licence for tenant'; END IF;
  IF NOT EXISTS(SELECT 1 FROM licensing.seat_allocation s WHERE s.licence_id=v_lic.id AND s.user_account_id=p_user_id AND s.released_at IS NULL)
   THEN RAISE EXCEPTION 'No active seat assigned to user'; END IF;
 END IF;
 INSERT INTO licensing.registered_device(user_account_id,device_fingerprint_hash,device_type_key,device_name)
 VALUES(p_user_id,p_device_hash,p_device_type_key,p_device_name)
 ON CONFLICT(user_account_id,device_fingerprint_hash) DO UPDATE SET last_seen_at=now(),revoked_at=NULL
 RETURNING id INTO v_device;
 IF p_tenant_id IS NOT NULL THEN
  SELECT count(DISTINCT registered_device_id) INTO v_active_devices FROM licensing.user_session
   WHERE user_account_id=p_user_id AND ended_at IS NULL AND registered_device_id<>v_device;
  IF v_active_devices+1 > v_lic.maximum_devices_per_user THEN RAISE EXCEPTION 'Device limit reached'; END IF;
 END IF;
 UPDATE licensing.user_session SET ended_at=now(),end_reason_key='session_end_reason.device_replaced'
  WHERE user_account_id=p_user_id AND registered_device_id=v_device AND ended_at IS NULL;
 INSERT INTO licensing.user_session(user_account_id,registered_device_id,tenant_id,ip_address,user_agent)
 VALUES(p_user_id,v_device,p_tenant_id,p_ip,p_user_agent) RETURNING id INTO v_session;
 RETURN v_session;
END $$;

-- Sensitive actions should be recorded by the API using security.audit_event in the same business transaction.
-- Example action codes: candidate.profile.view, candidate.profile.download, application.status.change,
-- wallet.debit, role.grant, gig.assignment.accept, platform.break_glass.access.

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V010', 'V010__workflow_functions_and_audit_triggers.sql', 'f6c1d881c400a0297b49cc8adbe1e17ec2f09588c472eebca191658863df99d1');
COMMIT;

-- V011__consultant_candidate_grant.sql | sha256=33d7bd6fd3547de5c34125a7edbf2c14db825c0a874406e9c24d95bd1cf115fd
BEGIN;
-- A candidate submitted through an accepted consultant engagement becomes visible to the engaged hiring tenant.
CREATE OR REPLACE FUNCTION sourcing.grant_sourced_candidate_access()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,sourcing,profile AS $$
DECLARE v_tenant_id uuid; v_organisation_id uuid; v_actor_id uuid;
BEGIN
 v_actor_id := coalesce(NEW.created_by, nullif(current_setting('app.user_id',true),'')::uuid);
 SELECT e.tenant_id,j.organisation_id INTO v_tenant_id,v_organisation_id
 FROM sourcing.consultant_engagement e JOIN sourcing.sourcing_request sr ON sr.id=e.sourcing_request_id
 JOIN recruitment.job_requirement j ON j.id=sr.job_requirement_id
 WHERE e.id=NEW.consultant_engagement_id AND e.consultant_user_id=v_actor_id
   AND e.engagement_status_key='engagement_status.accepted' AND e.accepted_at IS NOT NULL;
 IF v_tenant_id IS NULL OR v_tenant_id <> NEW.tenant_id THEN RAISE EXCEPTION 'Sourcing candidate requires an accepted engagement owned by the current consultant'; END IF;
 IF EXISTS(SELECT 1 FROM profile.blocked_party b WHERE b.candidate_profile_id=NEW.candidate_profile_id AND b.revoked_at IS NULL
   AND (b.blocked_organisation_id=v_organisation_id OR b.blocked_user_account_id=v_actor_id)) THEN
   RAISE EXCEPTION 'Candidate has blocked this employer or consultant';
 END IF;
 INSERT INTO profile.candidate_access_grant(candidate_profile_id,tenant_id,purpose_key,granted_by)
 VALUES(NEW.candidate_profile_id,NEW.tenant_id,'grant_purpose.sourcing',v_actor_id)
 ON CONFLICT(candidate_profile_id,tenant_id,purpose_key) WHERE revoked_at IS NULL DO NOTHING;
 RETURN NEW;
END $$;
-- created_by is populated by the API; if omitted, the trigger resolves the trusted user context.
ALTER TABLE sourcing.sourced_candidate ADD COLUMN created_by uuid REFERENCES identity.user_account(id);
CREATE TRIGGER trg_sourced_candidate_profile_access AFTER INSERT ON sourcing.sourced_candidate
 FOR EACH ROW EXECUTE FUNCTION sourcing.grant_sourced_candidate_access();

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V011', 'V011__consultant_candidate_grant.sql', '33d7bd6fd3547de5c34125a7edbf2c14db825c0a874406e9c24d95bd1cf115fd');
COMMIT;

-- V012__consent_integration_and_access_hardening.sql | sha256=62747e7eb13153f61f84344274b7ba190bcb802904e44e050927bb665a5226bd
BEGIN;
-- Consent, verification, and source-system reconciliation records.
CREATE TABLE identity.consent_record (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    purpose_code varchar(100) NOT NULL, jurisdiction_country_code char(2) REFERENCES master.country(country_code),
    policy_version varchar(80) NOT NULL, consented boolean NOT NULL, captured_at timestamptz NOT NULL DEFAULT now(),
    revoked_at timestamptz, capture_channel varchar(80), evidence_reference varchar(180), metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
    CHECK(revoked_at IS NULL OR revoked_at>=captured_at)
);
CREATE INDEX idx_consent_user_purpose_time ON identity.consent_record(user_account_id,purpose_code,captured_at DESC);
CREATE TABLE identity.identity_verification (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    provider_code varchar(80) NOT NULL, verification_type varchar(80) NOT NULL,
    provider_subject_token varchar(255) NOT NULL, verification_status_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    verified_at timestamptz, expires_at timestamptz, created_at timestamptz NOT NULL DEFAULT now(), metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
    UNIQUE(provider_code,provider_subject_token)
);
CREATE TABLE organisation.verification_event (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), organisation_id uuid NOT NULL REFERENCES organisation.organisation(id) ON DELETE RESTRICT,
    provider_code varchar(80) NOT NULL, verification_type varchar(80) NOT NULL,
    provider_reference_token varchar(255) NOT NULL, verification_status_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    checked_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz, metadata jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_org_verification_latest ON organisation.verification_event(organisation_id,checked_at DESC);

CREATE TABLE integration.external_record_map (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), source_system varchar(80) NOT NULL, entity_type varchar(80) NOT NULL,
    source_record_id varchar(180) NOT NULL, internal_record_id uuid NOT NULL,
    sync_direction varchar(20) NOT NULL CHECK(sync_direction IN ('inbound','outbound','bidirectional')),
    source_updated_at timestamptz, last_synced_at timestamptz, source_payload_hash char(64),
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE(source_system,entity_type,source_record_id), UNIQUE(source_system,entity_type,internal_record_id)
);
CREATE TABLE integration.sync_conflict (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, source_system varchar(80) NOT NULL,
    entity_type varchar(80) NOT NULL, source_record_id varchar(180) NOT NULL,
    internal_record_id uuid, conflict_type varchar(80) NOT NULL, source_payload jsonb NOT NULL,
    internal_snapshot jsonb NOT NULL, resolution_code varchar(80), resolved_by uuid REFERENCES identity.user_account(id),
    detected_at timestamptz NOT NULL DEFAULT now(), resolved_at timestamptz
);
CREATE INDEX idx_sync_conflict_open ON integration.sync_conflict(source_system,detected_at) WHERE resolved_at IS NULL;
CREATE TABLE integration.sync_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, source_system varchar(80) NOT NULL,
    entity_type varchar(80) NOT NULL, source_record_id varchar(180), direction varchar(20) NOT NULL,
    outcome_code varchar(60) NOT NULL, occurred_at timestamptz NOT NULL DEFAULT now(), details jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_sync_event_source_time ON integration.sync_event(source_system,occurred_at DESC);

CREATE TABLE profile.job_search_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, candidate_profile_id uuid REFERENCES profile.candidate_profile(id) ON DELETE SET NULL,
    query_text varchar(500), filters jsonb NOT NULL DEFAULT '{}'::jsonb, result_count integer NOT NULL DEFAULT 0 CHECK(result_count>=0),
    searched_at timestamptz NOT NULL DEFAULT now(), session_id uuid
);
CREATE INDEX idx_job_search_event_candidate_time ON profile.job_search_event(candidate_profile_id,searched_at DESC);
CREATE TABLE profile.candidate_activity_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, candidate_profile_id uuid REFERENCES profile.candidate_profile(id) ON DELETE SET NULL,
    user_account_id uuid REFERENCES identity.user_account(id) ON DELETE SET NULL, activity_code varchar(80) NOT NULL,
    occurred_at timestamptz NOT NULL DEFAULT now(), metadata jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_candidate_activity_candidate_time ON profile.candidate_activity_event(candidate_profile_id,occurred_at DESC);

-- Time-limited platform break-glass access. It permits workspace oversight but not raw candidate PII by itself.
CREATE TABLE security.platform_access_session (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    reason varchar(500) NOT NULL, request_id varchar(100), started_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL DEFAULT (now()+interval '30 minutes'), ended_at timestamptz,
    CHECK(expires_at>started_at), CHECK(ended_at IS NULL OR ended_at>=started_at)
);
CREATE INDEX idx_platform_access_user_active ON security.platform_access_session(user_account_id,expires_at DESC) WHERE ended_at IS NULL;
CREATE OR REPLACE FUNCTION security.platform_access_active()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,security AS $$
 SELECT EXISTS(SELECT 1 FROM security.platform_access_session s
  WHERE s.id=nullif(current_setting('app.platform_access_session_id',true),'')::uuid
    AND s.user_account_id=security.current_user_id() AND s.ended_at IS NULL AND s.expires_at>now())
$$;
CREATE OR REPLACE FUNCTION security.open_platform_access(p_reason text,p_request_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,security,identity AS $$
DECLARE v_id uuid;
BEGIN
 IF p_reason IS NULL OR length(trim(p_reason))<12 THEN RAISE EXCEPTION 'A meaningful break-glass reason (at least 12 characters) is required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM security.platform_role_grant pg JOIN security.role_definition rd ON rd.id=pg.role_definition_id
   WHERE pg.user_account_id=security.current_user_id() AND pg.revoked_at IS NULL AND rd.role_code='platform_admin')
 THEN RAISE EXCEPTION 'Platform administrator role required'; END IF;
 INSERT INTO security.platform_access_session(user_account_id,reason,request_id)
 VALUES(security.current_user_id(),p_reason,p_request_id) RETURNING id INTO v_id;
 PERFORM set_config('app.platform_access_session_id',v_id::text,true);
 INSERT INTO security.audit_event(actor_user_id,action_code,resource_type,resource_id,request_id,metadata)
 VALUES(security.current_user_id(),'platform.break_glass.open','platform_access_session',v_id,p_request_id,jsonb_build_object('reason',p_reason));
 RETURN v_id;
END $$;
CREATE OR REPLACE FUNCTION security.close_platform_access()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,security AS $$
DECLARE v_id uuid;
BEGIN
 v_id:=nullif(current_setting('app.platform_access_session_id',true),'')::uuid;
 IF v_id IS NOT NULL THEN
  UPDATE security.platform_access_session SET ended_at=now() WHERE id=v_id AND user_account_id=security.current_user_id() AND ended_at IS NULL;
  INSERT INTO security.audit_event(actor_user_id,action_code,resource_type,resource_id)
  VALUES(security.current_user_id(),'platform.break_glass.close','platform_access_session',v_id);
 END IF;
 PERFORM set_config('app.platform_access_session_id','',true);
END $$;

-- Candidate PII access requires both a tenant-purpose grant AND the correct relationship to the candidate.
CREATE OR REPLACE FUNCTION security.can_access_candidate_profile(p_candidate_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,security,tenant,recruitment,sourcing,profile AS $$
 SELECT security.is_tenant_member(security.current_tenant_id())
   AND security.has_candidate_grant(p_candidate_id,security.current_tenant_id())
   AND NOT security.is_blocked_from_candidate(p_candidate_id)
   AND (
     security.has_tenant_role(security.current_tenant_id(),'tenant_admin')
     OR security.has_tenant_role(security.current_tenant_id(),'employer_admin')
     OR (security.has_tenant_role(security.current_tenant_id(),'placement_officer'))
     OR (security.has_tenant_role(security.current_tenant_id(),'recruiter') AND EXISTS(
        SELECT 1 FROM recruitment.application a JOIN recruitment.job_team_member tm ON tm.job_requirement_id=a.job_requirement_id
        WHERE a.candidate_profile_id=p_candidate_id AND a.tenant_id=security.current_tenant_id()
          AND tm.tenant_id=security.current_tenant_id() AND tm.user_account_id=security.current_user_id() AND tm.revoked_at IS NULL))
     OR (security.has_tenant_role(security.current_tenant_id(),'consultant') AND EXISTS(
        SELECT 1 FROM sourcing.sourced_candidate sc JOIN sourcing.consultant_engagement e ON e.id=sc.consultant_engagement_id
        WHERE sc.candidate_profile_id=p_candidate_id AND sc.tenant_id=security.current_tenant_id()
          AND e.consultant_user_id=security.current_user_id() AND e.engagement_status_key='engagement_status.accepted' AND e.accepted_at IS NOT NULL))
   )
$$;

DROP POLICY candidate_tenant_grant_read ON profile.candidate_profile;
CREATE POLICY candidate_tenant_relationship_read ON profile.candidate_profile FOR SELECT
 USING(security.can_access_candidate_profile(id));
DROP POLICY candidate_contact_self_or_grant ON profile.candidate_contact;
CREATE POLICY candidate_contact_self_or_relationship ON profile.candidate_contact FOR SELECT
 USING(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id())
 OR (visibility_key='visibility.granted' AND security.can_access_candidate_profile(candidate_profile_id)));

DROP POLICY candidate_education_grant_read ON profile.candidate_education;
CREATE POLICY candidate_education_relationship_read ON profile.candidate_education FOR SELECT USING(security.can_access_candidate_profile(candidate_profile_id));
DROP POLICY candidate_experience_grant_read ON profile.candidate_experience;
CREATE POLICY candidate_experience_relationship_read ON profile.candidate_experience FOR SELECT USING(security.can_access_candidate_profile(candidate_profile_id));
DROP POLICY candidate_skill_grant_read ON profile.candidate_skill;
CREATE POLICY candidate_skill_relationship_read ON profile.candidate_skill FOR SELECT USING(security.can_access_candidate_profile(candidate_profile_id));
DROP POLICY candidate_language_grant_read ON profile.candidate_language;
CREATE POLICY candidate_language_relationship_read ON profile.candidate_language FOR SELECT USING(security.can_access_candidate_profile(candidate_profile_id));
DROP POLICY candidate_project_grant_read ON profile.candidate_project;
CREATE POLICY candidate_project_relationship_read ON profile.candidate_project FOR SELECT USING(security.can_access_candidate_profile(candidate_profile_id));
DROP POLICY resume_document_grant_read ON profile.resume_document;
CREATE POLICY resume_document_relationship_read ON profile.resume_document FOR SELECT
 USING(document_status_key='document_status.clean' AND security.can_access_candidate_profile(candidate_profile_id));

-- A university's placement officer sees an employer-owned application only where a separate visibility grant exists.
DROP POLICY application_read_scope ON recruitment.application;
CREATE POLICY application_read_scope ON recruitment.application FOR SELECT
 USING(
   (tenant_id=security.current_tenant_id() AND (
      candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
      OR security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')
      OR security.is_assigned_job_member(job_requirement_id,tenant_id)
   ))
   OR (EXISTS(SELECT 1 FROM recruitment.application_visibility_grant vg WHERE vg.application_id=application.id
        AND vg.tenant_id=security.current_tenant_id() AND vg.revoked_at IS NULL AND (vg.expires_at IS NULL OR vg.expires_at>now()))
       AND security.is_tenant_member(security.current_tenant_id())
       AND (security.has_tenant_role(security.current_tenant_id(),'placement_officer') OR security.has_tenant_role(security.current_tenant_id(),'tenant_admin')))
   OR security.platform_access_active()
 );

-- Platform oversight can read tenant-scoped workspace records only in an audited, time-limited break-glass session.
CREATE POLICY tenant_platform_read ON tenant.tenant FOR SELECT USING(security.platform_access_active());
CREATE POLICY tenant_membership_platform_read ON tenant.tenant_membership FOR SELECT USING(security.platform_access_active());
CREATE POLICY tenant_role_grant_platform_read ON tenant.tenant_role_grant FOR SELECT USING(security.platform_access_active());
CREATE POLICY organisation_platform_read ON organisation.organisation FOR SELECT USING(security.platform_access_active());
CREATE POLICY job_platform_read ON recruitment.job_requirement FOR SELECT USING(security.platform_access_active());
CREATE POLICY application_platform_read ON recruitment.application FOR SELECT USING(security.platform_access_active());
CREATE POLICY gig_request_platform_read ON gig.gig_request FOR SELECT USING(security.platform_access_active());
-- Candidate profile/contact PII is intentionally not included in platform break-glass policies here.

-- FK added after billing is present; profile-access history can now point to the corresponding debit ledger item.
ALTER TABLE recruitment.profile_access_event ADD CONSTRAINT fk_profile_access_credit_ledger
 FOREIGN KEY(credit_ledger_entry_id) REFERENCES billing.wallet_ledger_entry(id) ON DELETE RESTRICT;

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V012', 'V012__consent_integration_and_access_hardening.sql', '62747e7eb13153f61f84344274b7ba190bcb802904e44e050927bb665a5226bd');
COMMIT;

-- V013__tier_two_extensions.sql | sha256=0f0c17a658be42da34229f38315e42c9619d26bed985e3e629854e225e398197
BEGIN;
CREATE SCHEMA IF NOT EXISTS learning;
CREATE SCHEMA IF NOT EXISTS community;

CREATE TABLE profile.resume_template (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), template_code varchar(80) NOT NULL UNIQUE,
    template_name varchar(160) NOT NULL, description varchar(500), is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE profile.resume_template_translation (
    resume_template_id uuid NOT NULL REFERENCES profile.resume_template(id) ON DELETE CASCADE,
    language_code varchar(15) NOT NULL, display_name varchar(160) NOT NULL, help_text varchar(1000),
    PRIMARY KEY(resume_template_id,language_code)
);
CREATE TABLE profile.self_assessment (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    assessment_code varchar(80) NOT NULL, title varchar(180) NOT NULL, started_at timestamptz NOT NULL DEFAULT now(),
    completed_at timestamptz, score numeric(7,2), maximum_score numeric(7,2), result_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
    CHECK(completed_at IS NULL OR completed_at>=started_at), CHECK(score IS NULL OR score>=0),
    CHECK(maximum_score IS NULL OR maximum_score>0), CHECK(score IS NULL OR maximum_score IS NULL OR score<=maximum_score)
);
CREATE INDEX idx_self_assessment_candidate_time ON profile.self_assessment(candidate_profile_id,started_at DESC);
CREATE TABLE profile.self_assessment_response (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), self_assessment_id uuid NOT NULL REFERENCES profile.self_assessment(id) ON DELETE CASCADE,
    question_key varchar(100) NOT NULL, response_payload jsonb NOT NULL, score numeric(7,2), answered_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE(self_assessment_id,question_key)
);
CREATE TABLE learning.course_catalog (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), provider_code varchar(80), external_course_id varchar(180),
    course_name varchar(220) NOT NULL, course_url varchar(500), language_code varchar(15) NOT NULL DEFAULT 'en',
    skill_id uuid REFERENCES master.skill(id) ON DELETE SET NULL, is_active boolean NOT NULL DEFAULT true,
    UNIQUE(provider_code,external_course_id)
);
CREATE TABLE learning.course_enrolment (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    course_id uuid NOT NULL REFERENCES learning.course_catalog(id) ON DELETE RESTRICT,
    enrolment_status varchar(40) NOT NULL CHECK(enrolment_status IN ('enrolled','in_progress','completed','withdrawn')),
    enrolled_at timestamptz NOT NULL DEFAULT now(), completed_at timestamptz, certificate_reference varchar(240),
    UNIQUE(candidate_profile_id,course_id), CHECK(completed_at IS NULL OR completed_at>=enrolled_at)
);
CREATE INDEX idx_course_enrolment_candidate ON learning.course_enrolment(candidate_profile_id,enrolled_at DESC);
CREATE TABLE recruitment.candidate_referral (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), referrer_user_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    referred_candidate_profile_id uuid NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE RESTRICT,
    job_requirement_id uuid REFERENCES recruitment.job_requirement(id) ON DELETE SET NULL,
    referral_code varchar(80) NOT NULL UNIQUE, referral_status varchar(40) NOT NULL DEFAULT 'submitted'
      CHECK(referral_status IN ('submitted','reviewing','accepted','rejected','expired')),
    created_at timestamptz NOT NULL DEFAULT now(), accepted_at timestamptz
);
CREATE INDEX idx_candidate_referral_candidate ON recruitment.candidate_referral(referred_candidate_profile_id,created_at DESC);
CREATE TABLE community.community_post (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), author_user_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    tenant_id uuid REFERENCES tenant.tenant(id) ON DELETE RESTRICT, language_code varchar(15) NOT NULL DEFAULT 'en',
    body text NOT NULL, visibility_code varchar(30) NOT NULL DEFAULT 'public' CHECK(visibility_code IN ('public','tenant','private')),
    created_at timestamptz NOT NULL DEFAULT now(), edited_at timestamptz, removed_at timestamptz
);
CREATE INDEX idx_community_post_tenant_time ON community.community_post(tenant_id,created_at DESC) WHERE removed_at IS NULL;
CREATE TABLE community.community_reaction (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), post_id uuid NOT NULL REFERENCES community.community_post(id) ON DELETE CASCADE,
    user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    reaction_code varchar(30) NOT NULL CHECK(reaction_code IN ('like','helpful','celebrate','insightful')),
    created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(post_id,user_account_id,reaction_code)
);

ALTER TABLE profile.self_assessment ENABLE ROW LEVEL SECURITY;
CREATE POLICY self_assessment_owner ON profile.self_assessment FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
ALTER TABLE profile.self_assessment_response ENABLE ROW LEVEL SECURITY;
CREATE POLICY self_assessment_response_owner ON profile.self_assessment_response FOR ALL
 USING(EXISTS(SELECT 1 FROM profile.self_assessment sa WHERE sa.id=self_assessment_id AND security.owns_candidate_profile(sa.candidate_profile_id)))
 WITH CHECK(EXISTS(SELECT 1 FROM profile.self_assessment sa WHERE sa.id=self_assessment_id AND security.owns_candidate_profile(sa.candidate_profile_id)));
ALTER TABLE learning.course_enrolment ENABLE ROW LEVEL SECURITY;
CREATE POLICY course_enrolment_owner ON learning.course_enrolment FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
ALTER TABLE recruitment.candidate_referral ENABLE ROW LEVEL SECURITY;
CREATE POLICY referral_referrer_read ON recruitment.candidate_referral FOR SELECT USING(referrer_user_id=security.current_user_id());
CREATE POLICY referral_referrer_insert ON recruitment.candidate_referral FOR INSERT WITH CHECK(referrer_user_id=security.current_user_id());
ALTER TABLE community.community_post ENABLE ROW LEVEL SECURITY;
CREATE POLICY community_post_public_read ON community.community_post FOR SELECT USING(visibility_code='public' AND removed_at IS NULL);
CREATE POLICY community_post_author_write ON community.community_post FOR ALL USING(author_user_id=security.current_user_id()) WITH CHECK(author_user_id=security.current_user_id());
ALTER TABLE community.community_reaction ENABLE ROW LEVEL SECURITY;
CREATE POLICY community_reaction_public_read ON community.community_reaction FOR SELECT USING(true);
CREATE POLICY community_reaction_self_write ON community.community_reaction FOR ALL USING(user_account_id=security.current_user_id()) WITH CHECK(user_account_id=security.current_user_id());

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V013', 'V013__tier_two_extensions.sql', '0f0c17a658be42da34229f38315e42c9619d26bed985e3e629854e225e398197');
COMMIT;

-- V014__operational_rls_and_privileged_functions.sql | sha256=0443b49876fde95d762b574dfcdf0b62f88a1e3036ee18761609860891b64fdf
BEGIN;
-- A gig worker is also a person-level actor and may browse public gig requests without being a tenant member.
CREATE OR REPLACE FUNCTION security.is_gig_worker_account(p_user_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,gig AS $$
 SELECT EXISTS(SELECT 1 FROM gig.gig_worker_profile g WHERE g.user_account_id=p_user_id AND g.worker_status_key='gig_worker_status.active')
$$;
CREATE OR REPLACE FUNCTION security.set_request_context(p_user_id uuid,p_tenant_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,security AS $$
BEGIN
 IF p_user_id IS NULL THEN RAISE EXCEPTION 'Authenticated user context is required'; END IF;
 IF p_tenant_id IS NOT NULL AND NOT security.is_tenant_member(p_tenant_id,p_user_id)
    AND NOT security.is_candidate_account(p_user_id) AND NOT security.is_gig_worker_account(p_user_id)
    AND NOT EXISTS(SELECT 1 FROM security.platform_role_grant pg JOIN security.role_definition rd ON rd.id=pg.role_definition_id
                   WHERE pg.user_account_id=p_user_id AND pg.revoked_at IS NULL AND rd.role_code='platform_admin')
 THEN RAISE EXCEPTION 'User is not authorised for requested tenant context'; END IF;
 PERFORM set_config('app.user_id',p_user_id::text,true);
 PERFORM set_config('app.tenant_id',coalesce(p_tenant_id::text,''),true);
END $$;

-- Application event and questionnaire tables inherit visibility from their parent application/job.
ALTER TABLE recruitment.application_status_event ENABLE ROW LEVEL SECURITY;
CREATE POLICY application_event_parent_visibility ON recruitment.application_status_event FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.application a WHERE a.id=application_id));
ALTER TABLE recruitment.job_skill ENABLE ROW LEVEL SECURITY;
CREATE POLICY job_skill_parent_visibility ON recruitment.job_skill FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.job_requirement j WHERE j.id=job_requirement_id));
ALTER TABLE recruitment.job_questionnaire ENABLE ROW LEVEL SECURITY;
CREATE POLICY questionnaire_job_visibility ON recruitment.job_questionnaire FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.job_requirement j WHERE j.id=job_requirement_id));
ALTER TABLE recruitment.questionnaire_question ENABLE ROW LEVEL SECURITY;
CREATE POLICY question_parent_visibility ON recruitment.questionnaire_question FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.job_questionnaire q JOIN recruitment.job_requirement j ON j.id=q.job_requirement_id WHERE q.id=questionnaire_id));
ALTER TABLE recruitment.question_option ENABLE ROW LEVEL SECURITY;
CREATE POLICY question_option_parent_visibility ON recruitment.question_option FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.questionnaire_question q JOIN recruitment.job_questionnaire jq ON jq.id=q.questionnaire_id
  JOIN recruitment.job_requirement j ON j.id=jq.job_requirement_id WHERE q.id=question_id));
ALTER TABLE recruitment.application_answer ENABLE ROW LEVEL SECURITY;
CREATE POLICY application_answer_parent_visibility ON recruitment.application_answer FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.application a WHERE a.id=application_id));
CREATE POLICY application_answer_candidate_insert ON recruitment.application_answer FOR INSERT
 WITH CHECK(EXISTS(SELECT 1 FROM recruitment.application a JOIN profile.candidate_profile cp ON cp.id=a.candidate_profile_id
  WHERE a.id=application_id AND cp.user_account_id=security.current_user_id() AND a.application_status_key='application_status.applied'));
ALTER TABLE recruitment.application_answer_option ENABLE ROW LEVEL SECURITY;
CREATE POLICY application_answer_option_parent_visibility ON recruitment.application_answer_option FOR SELECT
 USING(EXISTS(SELECT 1 FROM recruitment.application_answer aa WHERE aa.id=application_answer_id));
CREATE POLICY application_answer_option_candidate_insert ON recruitment.application_answer_option FOR INSERT
 WITH CHECK(EXISTS(SELECT 1 FROM recruitment.application_answer aa JOIN recruitment.application a ON a.id=aa.application_id
  JOIN profile.candidate_profile cp ON cp.id=a.candidate_profile_id
  WHERE aa.id=application_answer_id AND cp.user_account_id=security.current_user_id() AND a.application_status_key='application_status.applied'));
ALTER TABLE recruitment.saved_job ENABLE ROW LEVEL SECURITY;
CREATE POLICY saved_job_candidate_owner ON recruitment.saved_job FOR ALL
 USING(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id()))
 WITH CHECK(EXISTS(SELECT 1 FROM profile.candidate_profile cp WHERE cp.id=candidate_profile_id AND cp.user_account_id=security.current_user_id()));
ALTER TABLE recruitment.application_visibility_grant ENABLE ROW LEVEL SECURITY;
CREATE POLICY application_visibility_tenant_read ON recruitment.application_visibility_grant FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id));

-- Candidate-owned consent and activity history.
ALTER TABLE identity.consent_record ENABLE ROW LEVEL SECURITY;
CREATE POLICY consent_record_owner ON identity.consent_record FOR SELECT
 USING(user_account_id=security.current_user_id());
CREATE POLICY consent_record_insert_owner ON identity.consent_record FOR INSERT
 WITH CHECK(user_account_id=security.current_user_id());
ALTER TABLE profile.job_search_event ENABLE ROW LEVEL SECURITY;
CREATE POLICY job_search_event_owner ON profile.job_search_event FOR ALL
 USING(security.owns_candidate_profile(candidate_profile_id)) WITH CHECK(security.owns_candidate_profile(candidate_profile_id));
ALTER TABLE profile.candidate_activity_event ENABLE ROW LEVEL SECURITY;
CREATE POLICY candidate_activity_owner ON profile.candidate_activity_event FOR SELECT
 USING(user_account_id=security.current_user_id() OR security.owns_candidate_profile(candidate_profile_id));

-- Gig worker and requester visibility. The worker may read their own submitted applications/assignments.
ALTER TABLE gig.gig_worker_profile ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_worker_profile_self ON gig.gig_worker_profile FOR ALL
 USING(user_account_id=security.current_user_id()) WITH CHECK(user_account_id=security.current_user_id());
CREATE POLICY gig_worker_profile_public_read ON gig.gig_worker_profile FOR SELECT USING(worker_status_key='gig_worker_status.active');
ALTER TABLE gig.gig_service_offering ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_service_public_read ON gig.gig_service_offering FOR SELECT USING(is_active);
CREATE POLICY gig_service_worker_write ON gig.gig_service_offering FOR ALL
 USING(EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()))
 WITH CHECK(EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()));
ALTER TABLE gig.worker_availability ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_availability_worker_owner ON gig.worker_availability FOR ALL
 USING(EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()))
 WITH CHECK(EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()));
CREATE POLICY gig_request_open_worker_read ON gig.gig_request FOR SELECT
 USING(request_status_key='gig_request_status.open' AND security.is_gig_worker_account(security.current_user_id()));
DROP POLICY gig_application_tenant_scope ON gig.gig_application;
CREATE POLICY gig_application_worker_or_tenant_read ON gig.gig_application FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id)
  OR EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()));
CREATE POLICY gig_application_worker_insert ON gig.gig_application FOR INSERT
 WITH CHECK(tenant_id=security.current_tenant_id() AND application_status_key='gig_application_status.applied'
  AND EXISTS(SELECT 1 FROM gig.gig_request r WHERE r.id=gig_request_id AND r.tenant_id=gig_application.tenant_id AND r.request_status_key='gig_request_status.open')
  AND EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()));
CREATE POLICY gig_application_tenant_update ON gig.gig_application FOR UPDATE
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
DROP POLICY gig_assignment_tenant_scope ON gig.gig_assignment;
CREATE POLICY gig_assignment_worker_or_tenant_read ON gig.gig_assignment FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_tenant_member(tenant_id)
  OR EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=gig_worker_profile_id AND gw.user_account_id=security.current_user_id()));
CREATE POLICY gig_assignment_tenant_write ON gig.gig_assignment FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
ALTER TABLE gig.external_fulfilment_reference ENABLE ROW LEVEL SECURITY;
CREATE POLICY gig_fulfilment_participant_read ON gig.external_fulfilment_reference FOR SELECT
 USING(EXISTS(SELECT 1 FROM gig.gig_assignment ga WHERE ga.id=gig_assignment_id AND
  (ga.tenant_id=security.current_tenant_id() AND security.is_tenant_member(ga.tenant_id)
   OR EXISTS(SELECT 1 FROM gig.gig_worker_profile gw WHERE gw.id=ga.gig_worker_profile_id AND gw.user_account_id=security.current_user_id()))));

-- Replace invoker functions with guarded SECURITY DEFINER functions so app roles cannot write ledger/session rows directly.
CREATE OR REPLACE FUNCTION billing.debit_wallet(p_wallet_id uuid,p_amount numeric,p_idempotency_key text,p_request_hash text,p_actor_id uuid,p_reference_type text DEFAULT NULL,p_reference_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,billing,security AS $$
DECLARE v_wallet billing.wallet%ROWTYPE; v_entry uuid; v_existing billing.wallet_ledger_entry%ROWTYPE;
BEGIN
 IF p_actor_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Actor context mismatch'; END IF;
 IF p_amount <= 0 THEN RAISE EXCEPTION 'Debit amount must be positive'; END IF;
 SELECT * INTO v_wallet FROM billing.wallet WHERE id=p_wallet_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Wallet not found' USING ERRCODE='P0002'; END IF;
 IF NOT (security.has_tenant_role(v_wallet.tenant_id,'tenant_admin') OR security.has_tenant_role(v_wallet.tenant_id,'billing_admin') OR security.has_tenant_role(v_wallet.tenant_id,'recruiter')) THEN RAISE EXCEPTION 'Wallet debit permission denied'; END IF;
 SELECT * INTO v_existing FROM billing.wallet_ledger_entry WHERE wallet_id=p_wallet_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN IF v_existing.request_hash<>p_request_hash THEN RAISE EXCEPTION 'Idempotency key reused with different request'; END IF; RETURN v_existing.id; END IF;
 IF v_wallet.wallet_status_key<>'wallet_status.active' OR v_wallet.available_balance<p_amount THEN RAISE EXCEPTION 'Wallet unavailable or insufficient balance'; END IF;
 UPDATE billing.wallet SET available_balance=available_balance-p_amount,updated_at=now() WHERE id=p_wallet_id;
 INSERT INTO billing.wallet_ledger_entry(wallet_id,entry_type_key,amount,balance_after,idempotency_key,request_hash,reference_type,reference_id,created_by)
 VALUES(p_wallet_id,'wallet_entry_type.debit',-p_amount,v_wallet.available_balance-p_amount,p_idempotency_key,p_request_hash,p_reference_type,p_reference_id,p_actor_id)
 RETURNING id INTO v_entry;
 RETURN v_entry;
END $$;
CREATE OR REPLACE FUNCTION billing.credit_wallet(p_wallet_id uuid,p_amount numeric,p_idempotency_key text,p_request_hash text,p_actor_id uuid,p_reference_type text DEFAULT NULL,p_reference_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,billing,security AS $$
DECLARE v_wallet billing.wallet%ROWTYPE; v_entry uuid; v_existing billing.wallet_ledger_entry%ROWTYPE;
BEGIN
 IF p_actor_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Actor context mismatch'; END IF;
 IF p_amount <= 0 THEN RAISE EXCEPTION 'Credit amount must be positive'; END IF;
 SELECT * INTO v_wallet FROM billing.wallet WHERE id=p_wallet_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Wallet not found' USING ERRCODE='P0002'; END IF;
 IF NOT (security.has_tenant_role(v_wallet.tenant_id,'tenant_admin') OR security.has_tenant_role(v_wallet.tenant_id,'billing_admin')) THEN RAISE EXCEPTION 'Wallet credit permission denied'; END IF;
 SELECT * INTO v_existing FROM billing.wallet_ledger_entry WHERE wallet_id=p_wallet_id AND idempotency_key=p_idempotency_key;
 IF FOUND THEN IF v_existing.request_hash<>p_request_hash THEN RAISE EXCEPTION 'Idempotency key reused with different request'; END IF; RETURN v_existing.id; END IF;
 UPDATE billing.wallet SET available_balance=available_balance+p_amount,updated_at=now() WHERE id=p_wallet_id;
 INSERT INTO billing.wallet_ledger_entry(wallet_id,entry_type_key,amount,balance_after,idempotency_key,request_hash,reference_type,reference_id,created_by)
 VALUES(p_wallet_id,'wallet_entry_type.credit',p_amount,v_wallet.available_balance+p_amount,p_idempotency_key,p_request_hash,p_reference_type,p_reference_id,p_actor_id)
 RETURNING id INTO v_entry;
 RETURN v_entry;
END $$;

CREATE OR REPLACE FUNCTION licensing.allocate_seat(p_licence_id uuid,p_tenant_id uuid,p_user_id uuid,p_actor_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,licensing,security AS $$
DECLARE v_lic licensing.licence%ROWTYPE; v_count integer; v_id uuid;
BEGIN
 IF p_actor_id IS DISTINCT FROM security.current_user_id() OR NOT (security.has_tenant_role(p_tenant_id,'tenant_admin') OR security.has_tenant_role(p_tenant_id,'billing_admin')) THEN RAISE EXCEPTION 'Seat allocation permission denied'; END IF;
 SELECT * INTO v_lic FROM licensing.licence WHERE id=p_licence_id AND tenant_id=p_tenant_id FOR UPDATE;
 IF NOT FOUND OR v_lic.licence_status_key<>'licence_status.active' THEN RAISE EXCEPTION 'Active licence not found'; END IF;
 SELECT id INTO v_id FROM licensing.seat_allocation WHERE licence_id=p_licence_id AND user_account_id=p_user_id AND released_at IS NULL;
 IF FOUND THEN RETURN v_id; END IF;
 SELECT count(*) INTO v_count FROM licensing.seat_allocation WHERE licence_id=p_licence_id AND released_at IS NULL;
 IF v_count>=v_lic.maximum_users THEN RAISE EXCEPTION 'Licence seat limit reached'; END IF;
 INSERT INTO licensing.seat_allocation(tenant_id,licence_id,user_account_id,allocated_by) VALUES(p_tenant_id,p_licence_id,p_user_id,p_actor_id) RETURNING id INTO v_id;
 RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION licensing.open_user_session(p_user_id uuid,p_tenant_id uuid,p_device_hash char(64),p_device_type_key text,p_device_name text,p_ip inet,p_user_agent text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,licensing,security,identity AS $$
DECLARE v_lic licensing.licence%ROWTYPE; v_device uuid; v_session uuid; v_active_devices integer;
BEGIN
 IF p_user_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Session user context mismatch'; END IF;
 IF p_tenant_id IS NOT NULL THEN
  IF NOT security.is_tenant_member(p_tenant_id,p_user_id) THEN RAISE EXCEPTION 'User is not a tenant member'; END IF;
  SELECT l.* INTO v_lic FROM licensing.licence l WHERE l.tenant_id=p_tenant_id AND l.licence_status_key='licence_status.active'
   ORDER BY l.created_at DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No active licence for tenant'; END IF;
  IF NOT EXISTS(SELECT 1 FROM licensing.seat_allocation s WHERE s.licence_id=v_lic.id AND s.user_account_id=p_user_id AND s.released_at IS NULL)
   THEN RAISE EXCEPTION 'No active seat assigned to user'; END IF;
 END IF;
 INSERT INTO licensing.registered_device(user_account_id,device_fingerprint_hash,device_type_key,device_name)
 VALUES(p_user_id,p_device_hash,p_device_type_key,p_device_name)
 ON CONFLICT(user_account_id,device_fingerprint_hash) DO UPDATE SET last_seen_at=now(),revoked_at=NULL RETURNING id INTO v_device;
 IF p_tenant_id IS NOT NULL THEN
  SELECT count(DISTINCT registered_device_id) INTO v_active_devices FROM licensing.user_session
   WHERE user_account_id=p_user_id AND ended_at IS NULL AND registered_device_id<>v_device;
  IF v_active_devices+1>v_lic.maximum_devices_per_user THEN RAISE EXCEPTION 'Device limit reached'; END IF;
 END IF;
 UPDATE licensing.user_session SET ended_at=now(),end_reason_key='session_end_reason.device_replaced'
 WHERE user_account_id=p_user_id AND registered_device_id=v_device AND ended_at IS NULL;
 INSERT INTO licensing.user_session(user_account_id,registered_device_id,tenant_id,ip_address,user_agent)
 VALUES(p_user_id,v_device,p_tenant_id,p_ip,p_user_agent) RETURNING id INTO v_session;
 RETURN v_session;
END $$;

CREATE OR REPLACE FUNCTION gig.accept_gig_application(p_application_id uuid,p_reviewer_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,gig,security AS $$
DECLARE v_app gig.gig_application%ROWTYPE; v_request gig.gig_request%ROWTYPE; v_assignment_id uuid;
BEGIN
 IF p_reviewer_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Reviewer context mismatch'; END IF;
 SELECT * INTO v_app FROM gig.gig_application WHERE id=p_application_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Gig application not found' USING ERRCODE='P0002'; END IF;
 IF v_app.tenant_id<>security.current_tenant_id() OR NOT (security.has_tenant_role(v_app.tenant_id,'tenant_admin') OR security.has_tenant_role(v_app.tenant_id,'employer_admin')) THEN RAISE EXCEPTION 'Gig acceptance permission denied'; END IF;
 SELECT * INTO v_request FROM gig.gig_request WHERE id=v_app.gig_request_id FOR UPDATE;
 IF v_app.application_status_key<>'gig_application_status.applied' THEN RAISE EXCEPTION 'Application is not pending'; END IF;
 IF v_request.request_status_key<>'gig_request_status.open' OR v_request.accepted_count>=v_request.capacity THEN RAISE EXCEPTION 'Gig request is not available'; END IF;
 UPDATE gig.gig_request SET accepted_count=accepted_count+1,updated_at=now() WHERE id=v_request.id;
 INSERT INTO gig.gig_assignment(tenant_id,gig_application_id,gig_worker_profile_id,gig_request_id,start_at,end_at)
 VALUES(v_app.tenant_id,v_app.id,v_app.gig_worker_profile_id,v_request.id,v_request.start_at,v_request.end_at) RETURNING id INTO v_assignment_id;
 UPDATE gig.gig_application SET application_status_key='gig_application_status.accepted',reviewed_at=now(),reviewed_by=p_reviewer_id WHERE id=v_app.id;
 RETURN v_assignment_id;
END $$;

-- Wallet and billing tables are readable only by tenant administrators/billing administrators.
DROP POLICY wallet_tenant_admin ON billing.wallet;
CREATE POLICY wallet_billing_read ON billing.wallet FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')));
CREATE POLICY wallet_billing_write ON billing.wallet FOR UPDATE
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')));
DROP POLICY wallet_ledger_tenant_scope ON billing.wallet_ledger_entry;
CREATE POLICY wallet_ledger_billing_read ON billing.wallet_ledger_entry FOR SELECT
 USING(EXISTS(SELECT 1 FROM billing.wallet w WHERE w.id=wallet_id AND w.tenant_id=security.current_tenant_id()
  AND (security.has_tenant_role(w.tenant_id,'tenant_admin') OR security.has_tenant_role(w.tenant_id,'billing_admin'))));
DROP POLICY licence_tenant_admin ON licensing.licence;
CREATE POLICY licence_billing_access ON licensing.licence FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')));
DROP POLICY seat_allocation_tenant_scope ON licensing.seat_allocation;
CREATE POLICY seat_allocation_user_or_admin ON licensing.seat_allocation FOR SELECT
 USING(user_account_id=security.current_user_id() OR (tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin'))));

-- User-owned notifications and support tickets.
ALTER TABLE communication.notification_preference ENABLE ROW LEVEL SECURITY;
CREATE POLICY notification_preference_owner ON communication.notification_preference FOR ALL
 USING(user_account_id=security.current_user_id()) WITH CHECK(user_account_id=security.current_user_id());
ALTER TABLE communication.notification_delivery ENABLE ROW LEVEL SECURITY;
CREATE POLICY notification_delivery_owner ON communication.notification_delivery FOR SELECT
 USING(user_account_id=security.current_user_id());
ALTER TABLE support.support_ticket ENABLE ROW LEVEL SECURITY;
CREATE POLICY support_ticket_requester_read ON support.support_ticket FOR SELECT
 USING(requester_user_id=security.current_user_id() OR assigned_to_user_id=security.current_user_id()
  OR (tenant_id=security.current_tenant_id() AND security.has_tenant_role(tenant_id,'tenant_admin')));
CREATE POLICY support_ticket_requester_insert ON support.support_ticket FOR INSERT WITH CHECK(requester_user_id=security.current_user_id() AND (tenant_id IS NULL OR tenant_id=security.current_tenant_id()));
CREATE POLICY support_ticket_requester_update ON support.support_ticket FOR UPDATE
 USING(requester_user_id=security.current_user_id() OR assigned_to_user_id=security.current_user_id())
 WITH CHECK(requester_user_id=security.current_user_id() OR assigned_to_user_id=security.current_user_id());
ALTER TABLE support.faq_article ENABLE ROW LEVEL SECURITY;
CREATE POLICY faq_published_read ON support.faq_article FOR SELECT USING(is_published);

-- Platform admins may inspect globally-scoped payment/subscription metadata only during an active break-glass session.
CREATE POLICY wallet_platform_read ON billing.wallet FOR SELECT USING(security.platform_access_active());
CREATE POLICY licence_platform_read ON licensing.licence FOR SELECT USING(security.platform_access_active());

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V014', 'V014__operational_rls_and_privileged_functions.sql', '0443b49876fde95d762b574dfcdf0b62f88a1e3036ee18761609860891b64fdf');
COMMIT;

-- V015__application_consent_and_consultant_workflows.sql | sha256=f726d79ad6c150bd1914cd2dec24f4c795df501d23a2817f7f694ff16d2fe396
BEGIN;
-- Candidate-approved application visibility for affiliated universities/placement cells.
CREATE UNIQUE INDEX uq_application_visibility_grant_active ON recruitment.application_visibility_grant(application_id,tenant_id,purpose_key) WHERE revoked_at IS NULL;
CREATE OR REPLACE FUNCTION recruitment.grant_application_visibility(p_application_id uuid,p_target_tenant_id uuid,purpose_key text,p_expires_at timestamptz DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,recruitment,profile,security AS $$
DECLARE v_candidate_id uuid; v_grant_id uuid;
BEGIN
 SELECT a.candidate_profile_id INTO v_candidate_id FROM recruitment.application a
 JOIN profile.candidate_profile cp ON cp.id=a.candidate_profile_id
 WHERE a.id=p_application_id AND cp.user_account_id=security.current_user_id();
 IF v_candidate_id IS NULL THEN RAISE EXCEPTION 'Only the candidate who owns this application can grant visibility'; END IF;
 IF NOT EXISTS(SELECT 1 FROM profile.candidate_tenant_affiliation af WHERE af.candidate_profile_id=v_candidate_id
   AND af.tenant_id=p_target_tenant_id AND af.affiliation_status_key='affiliation_status.active')
 THEN RAISE EXCEPTION 'Candidate does not have an active affiliation with target tenant'; END IF;
 IF p_purpose_key NOT IN ('grant_purpose.placement_support','grant_purpose.profile_download') THEN RAISE EXCEPTION 'Unsupported visibility purpose'; END IF;
 INSERT INTO recruitment.application_visibility_grant(application_id,tenant_id,purpose_key,expires_at,granted_by)
 VALUES(p_application_id,p_target_tenant_id,p_purpose_key,p_expires_at,security.current_user_id())
 ON CONFLICT(application_id,tenant_id,purpose_key) WHERE revoked_at IS NULL DO UPDATE SET expires_at=EXCLUDED.expires_at,granted_at=now(),granted_by=EXCLUDED.granted_by
 RETURNING id INTO v_grant_id;
 INSERT INTO profile.candidate_access_grant(candidate_profile_id,tenant_id,purpose_key,granted_by,expires_at)
 VALUES(v_candidate_id,p_target_tenant_id,p_purpose_key,security.current_user_id(),p_expires_at)
 ON CONFLICT(candidate_profile_id,tenant_id,purpose_key) WHERE revoked_at IS NULL DO UPDATE SET expires_at=EXCLUDED.expires_at,granted_at=now(),granted_by=EXCLUDED.granted_by;
 INSERT INTO security.audit_event(actor_user_id,tenant_id,action_code,resource_type,resource_id,metadata)
 VALUES(security.current_user_id(),p_target_tenant_id,'candidate.application.visibility.granted','application',p_application_id,
 jsonb_build_object('purpose',p_purpose_key,'expires_at',p_expires_at));
 RETURN v_grant_id;
END $$;

-- Consultant engagement invitations can be accepted or declined only by the invited consultant.
CREATE OR REPLACE FUNCTION security.is_consultant_engaged_for_job(p_job_id uuid,p_tenant_id uuid,p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,sourcing,recruitment AS $$
 SELECT EXISTS(SELECT 1 FROM sourcing.sourcing_request sr JOIN sourcing.consultant_engagement e ON e.sourcing_request_id=sr.id
  WHERE sr.job_requirement_id=p_job_id AND sr.tenant_id=p_tenant_id AND e.tenant_id=p_tenant_id
   AND e.consultant_user_id=p_user_id AND e.engagement_status_key='engagement_status.accepted' AND e.accepted_at IS NOT NULL)
$$;
CREATE POLICY job_accepted_consultant_read ON recruitment.job_requirement FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND security.is_consultant_engaged_for_job(id,tenant_id));
CREATE POLICY sourcing_request_consultant_read ON sourcing.sourcing_request FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND EXISTS(SELECT 1 FROM sourcing.consultant_engagement e
  WHERE e.sourcing_request_id=sourcing_request.id AND e.consultant_user_id=security.current_user_id()));
CREATE POLICY engagement_consultant_respond ON sourcing.consultant_engagement FOR UPDATE
 USING(consultant_user_id=security.current_user_id() AND engagement_status_key='engagement_status.invited')
 WITH CHECK(consultant_user_id=security.current_user_id() AND engagement_status_key IN ('engagement_status.accepted','engagement_status.declined'));
CREATE OR REPLACE FUNCTION sourcing.respond_to_engagement(p_engagement_id uuid,p_accept boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,sourcing,recruitment,security AS $$
DECLARE v_eng sourcing.consultant_engagement%ROWTYPE; v_open boolean;
BEGIN
 SELECT * INTO v_eng FROM sourcing.consultant_engagement WHERE id=p_engagement_id FOR UPDATE;
 IF NOT FOUND OR v_eng.consultant_user_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Consultant engagement not found for current user'; END IF;
 IF v_eng.engagement_status_key<>'engagement_status.invited' THEN RAISE EXCEPTION 'Engagement is no longer awaiting response'; END IF;
 SELECT j.open_to_consultants AND sr.request_status_key='sourcing_request_status.open' INTO v_open
 FROM sourcing.sourcing_request sr JOIN recruitment.job_requirement j ON j.id=sr.job_requirement_id WHERE sr.id=v_eng.sourcing_request_id;
 IF p_accept AND coalesce(v_open,false)=false THEN RAISE EXCEPTION 'This job is no longer open to consultants'; END IF;
 UPDATE sourcing.consultant_engagement SET engagement_status_key=CASE WHEN p_accept THEN 'engagement_status.accepted' ELSE 'engagement_status.declined' END,
  responded_at=now(),accepted_at=CASE WHEN p_accept THEN now() ELSE NULL END WHERE id=p_engagement_id;
 INSERT INTO security.audit_event(actor_user_id,tenant_id,action_code,resource_type,resource_id)
 VALUES(security.current_user_id(),v_eng.tenant_id,CASE WHEN p_accept THEN 'consultant.engagement.accepted' ELSE 'consultant.engagement.declined' END,'consultant_engagement',p_engagement_id);
END $$;

-- Sourcing and profile access event logs are restricted to their participants/tenant administrators.
ALTER TABLE sourcing.outreach_event ENABLE ROW LEVEL SECURITY;
CREATE POLICY outreach_actor_or_tenant_admin ON sourcing.outreach_event FOR SELECT
 USING(actor_user_id=security.current_user_id() OR (tenant_id=security.current_tenant_id() AND
  (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin'))));
CREATE POLICY outreach_actor_insert ON sourcing.outreach_event FOR INSERT
 WITH CHECK(actor_user_id=security.current_user_id() AND tenant_id=security.current_tenant_id());
ALTER TABLE recruitment.profile_access_event ENABLE ROW LEVEL SECURITY;
CREATE POLICY profile_access_candidate_or_admin_read ON recruitment.profile_access_event FOR SELECT
 USING(security.owns_candidate_profile(candidate_profile_id) OR (tenant_id=security.current_tenant_id() AND
  (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin'))));

-- The application-facing API uses the explicit grant and response functions, not direct table writes for these operations.

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V015', 'V015__application_consent_and_consultant_workflows.sql', 'f726d79ad6c150bd1914cd2dec24f4c795df501d23a2817f7f694ff16d2fe396');
COMMIT;

-- V016__field_level_privacy_and_final_policy_fixes.sql | sha256=3ed6bfcc5867fe3e63abe36b5f42221464dd22c3c9234716b97de7619acb8b34
BEGIN;
-- Candidate-approved discovery is available as a safe summary. PII/contact columns stay behind separate permission checks.
CREATE POLICY candidate_discoverable_summary_read ON profile.candidate_profile FOR SELECT
 USING(profile_visibility_key IN ('profile_visibility.discoverable','profile_visibility.public')
   AND security.is_tenant_member(security.current_tenant_id())
   AND (security.has_tenant_role(security.current_tenant_id(),'tenant_admin')
     OR security.has_tenant_role(security.current_tenant_id(),'employer_admin')
     OR security.has_tenant_role(security.current_tenant_id(),'recruiter')
     OR security.has_tenant_role(security.current_tenant_id(),'consultant')
     OR security.has_tenant_role(security.current_tenant_id(),'placement_officer'))
   AND NOT security.is_blocked_from_candidate(id));
CREATE VIEW profile.v_candidate_discovery WITH (security_invoker=true) AS
SELECT id,full_name,headline,summary,current_country_code,current_city_name,total_experience_months,
       profile_visibility_key,profile_completion_score,preferred_language,updated_at
FROM profile.candidate_profile
WHERE deleted_at IS NULL AND profile_status_key='profile_status.active'
 AND profile_visibility_key IN ('profile_visibility.discoverable','profile_visibility.public');

-- Candidate self insert and candidate self withdrawal; job owner/recruiter update rules remain separate.
CREATE POLICY candidate_self_insert ON profile.candidate_profile FOR INSERT
 WITH CHECK(user_account_id=security.current_user_id());
CREATE POLICY application_candidate_withdraw ON recruitment.application FOR UPDATE
 USING(candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
   AND application_status_key IN ('application_status.applied','application_status.screening','application_status.shortlisted','application_status.interview','application_status.offered'))
 WITH CHECK(candidate_profile_id IN (SELECT cp.id FROM profile.candidate_profile cp WHERE cp.user_account_id=security.current_user_id())
   AND application_status_key='application_status.withdrawn');

-- Tenant administrators and employer admins own gig requests and favourites/blacklists.
DROP POLICY gig_request_tenant_write ON gig.gig_request;
CREATE POLICY gig_request_tenant_write ON gig.gig_request FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));
DROP POLICY gig_worker_list_tenant_scope ON gig.worker_list_entry;
CREATE POLICY gig_worker_list_admin_scope ON gig.worker_list_entry FOR ALL
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')))
 WITH CHECK(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'employer_admin')));

-- Payment and invoice data are finance-restricted, not visible to every tenant member.
DROP POLICY payment_order_tenant_scope ON billing.payment_order;
CREATE POLICY payment_order_billing_read ON billing.payment_order FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')));
DROP POLICY invoice_tenant_scope ON billing.invoice;
CREATE POLICY invoice_billing_read ON billing.invoice FOR SELECT
 USING(tenant_id=security.current_tenant_id() AND (security.has_tenant_role(tenant_id,'tenant_admin') OR security.has_tenant_role(tenant_id,'billing_admin')));
DROP POLICY refund_tenant_scope ON billing.refund;
CREATE POLICY refund_billing_read ON billing.refund FOR SELECT
 USING(EXISTS(SELECT 1 FROM billing.payment_order po WHERE po.id=payment_order_id AND po.tenant_id=security.current_tenant_id()
  AND (security.has_tenant_role(po.tenant_id,'tenant_admin') OR security.has_tenant_role(po.tenant_id,'billing_admin'))));

-- Restrict organisation locations to organisation administrators.
DROP POLICY organisation_location_tenant ON organisation.organisation_location;
CREATE POLICY organisation_location_admin ON organisation.organisation_location FOR ALL
 USING(EXISTS(SELECT 1 FROM organisation.organisation o WHERE o.id=organisation_id AND o.tenant_id=security.current_tenant_id()
  AND (security.has_tenant_role(o.tenant_id,'tenant_admin') OR security.has_tenant_role(o.tenant_id,'employer_admin'))))
 WITH CHECK(EXISTS(SELECT 1 FROM organisation.organisation o WHERE o.id=organisation_id AND o.tenant_id=security.current_tenant_id()
  AND (security.has_tenant_role(o.tenant_id,'tenant_admin') OR security.has_tenant_role(o.tenant_id,'employer_admin'))));

-- Device limit is per user within the licence/tenant being authenticated, not across unrelated tenant contracts.
CREATE OR REPLACE FUNCTION licensing.open_user_session(p_user_id uuid,p_tenant_id uuid,p_device_hash char(64),p_device_type_key text,p_device_name text,p_ip inet,p_user_agent text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,licensing,security,identity AS $$
DECLARE v_lic licensing.licence%ROWTYPE; v_device uuid; v_session uuid; v_active_devices integer;
BEGIN
 IF p_user_id IS DISTINCT FROM security.current_user_id() THEN RAISE EXCEPTION 'Session user context mismatch'; END IF;
 IF p_tenant_id IS NOT NULL THEN
  IF NOT security.is_tenant_member(p_tenant_id,p_user_id) THEN RAISE EXCEPTION 'User is not a tenant member'; END IF;
  SELECT l.* INTO v_lic FROM licensing.licence l WHERE l.tenant_id=p_tenant_id AND l.licence_status_key='licence_status.active'
   ORDER BY l.created_at DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No active licence for tenant'; END IF;
  IF NOT EXISTS(SELECT 1 FROM licensing.seat_allocation s WHERE s.licence_id=v_lic.id AND s.user_account_id=p_user_id AND s.released_at IS NULL)
   THEN RAISE EXCEPTION 'No active seat assigned to user'; END IF;
 END IF;
 INSERT INTO licensing.registered_device(user_account_id,device_fingerprint_hash,device_type_key,device_name)
 VALUES(p_user_id,p_device_hash,p_device_type_key,p_device_name)
 ON CONFLICT(user_account_id,device_fingerprint_hash) DO UPDATE SET last_seen_at=now(),revoked_at=NULL RETURNING id INTO v_device;
 IF p_tenant_id IS NOT NULL THEN
  SELECT count(DISTINCT registered_device_id) INTO v_active_devices FROM licensing.user_session
   WHERE user_account_id=p_user_id AND tenant_id=p_tenant_id AND ended_at IS NULL AND registered_device_id<>v_device;
  IF v_active_devices+1>v_lic.maximum_devices_per_user THEN RAISE EXCEPTION 'Device limit reached'; END IF;
 END IF;
 UPDATE licensing.user_session SET ended_at=now(),end_reason_key='session_end_reason.device_replaced'
 WHERE user_account_id=p_user_id AND tenant_id IS NOT DISTINCT FROM p_tenant_id AND registered_device_id=v_device AND ended_at IS NULL;
 INSERT INTO licensing.user_session(user_account_id,registered_device_id,tenant_id,ip_address,user_agent)
 VALUES(p_user_id,v_device,p_tenant_id,p_ip,p_user_agent) RETURNING id INTO v_session;
 RETURN v_session;
END $$;

-- RLS support for worker list visibility and privacy contact details.
CREATE POLICY gig_request_platform_discovery_read ON gig.gig_request FOR SELECT
 USING(request_status_key='gig_request_status.open' AND security.is_gig_worker_account(security.current_user_id()));

CREATE POLICY profile_access_event_authorized_insert ON recruitment.profile_access_event FOR INSERT
 WITH CHECK(actor_user_id=security.current_user_id() AND (security.owns_candidate_profile(candidate_profile_id) OR security.can_access_candidate_profile(candidate_profile_id)));

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V016', 'V016__field_level_privacy_and_final_policy_fixes.sql', '3ed6bfcc5867fe3e63abe36b5f42221464dd22c3c9234716b97de7619acb8b34');
COMMIT;

-- V017__gig_acceptance_authorization_and_function_hardening.sql | sha256=5f20acaf7d5f74c989e4c8d6f9eb5a11cf62cc98b653b88809da4f96383a8dea
BEGIN;
-- Harden the gig acceptance path. Capacity, reviewer authority and assignment insertion are one atomic operation.
CREATE OR REPLACE FUNCTION gig.accept_gig_application(p_application_id uuid, p_reviewer_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,gig,security,master
AS $$
DECLARE
    v_app gig.gig_application%ROWTYPE;
    v_request gig.gig_request%ROWTYPE;
    v_assignment_id uuid;
BEGIN
    IF p_reviewer_id IS DISTINCT FROM security.current_user_id() THEN
        RAISE EXCEPTION 'Reviewer context does not match authenticated actor';
    END IF;

    SELECT * INTO v_app
    FROM gig.gig_application
    WHERE id=p_application_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Gig application not found' USING ERRCODE='P0002';
    END IF;

    IF v_app.tenant_id IS DISTINCT FROM security.current_tenant_id()
       OR NOT (security.has_tenant_role(v_app.tenant_id,'tenant_admin')
               OR security.has_tenant_role(v_app.tenant_id,'employer_admin')) THEN
        RAISE EXCEPTION 'Gig acceptance permission denied';
    END IF;

    SELECT * INTO v_request
    FROM gig.gig_request
    WHERE id=v_app.gig_request_id AND tenant_id=v_app.tenant_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Gig request not found in application tenant';
    END IF;
    IF v_app.application_status_key <> 'gig_application_status.applied' THEN
        RAISE EXCEPTION 'Gig application is not pending';
    END IF;
    IF v_request.request_status_key <> 'gig_request_status.open'
       OR v_request.accepted_count >= v_request.capacity THEN
        RAISE EXCEPTION 'Gig request is not available';
    END IF;

    -- The request row lock serializes capacity checks. The exclusion constraint serializes overlapping worker windows.
    UPDATE gig.gig_request
       SET accepted_count=accepted_count+1, updated_at=now()
     WHERE id=v_request.id;

    INSERT INTO gig.gig_assignment(
        tenant_id,gig_application_id,gig_worker_profile_id,gig_request_id,start_at,end_at
    ) VALUES (
        v_app.tenant_id,v_app.id,v_app.gig_worker_profile_id,v_request.id,v_request.start_at,v_request.end_at
    ) RETURNING id INTO v_assignment_id;

    UPDATE gig.gig_application
       SET application_status_key='gig_application_status.accepted',
           reviewed_at=now(),reviewed_by=p_reviewer_id
     WHERE id=v_app.id;

    INSERT INTO security.audit_event(
        actor_user_id,tenant_id,action_code,resource_type,resource_id,metadata
    ) VALUES (
        p_reviewer_id,v_app.tenant_id,'gig.application.accepted','gig_application',v_app.id,
        jsonb_build_object('gig_request_id',v_request.id,'gig_assignment_id',v_assignment_id)
    );

    RETURN v_assignment_id;
END;
$$;
REVOKE ALL ON FUNCTION gig.accept_gig_application(uuid,uuid) FROM PUBLIC;

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V017', 'V017__gig_acceptance_authorization_and_function_hardening.sql', '5f20acaf7d5f74c989e4c8d6f9eb5a11cf62cc98b653b88809da4f96383a8dea');
COMMIT;

-- V018__fix_request_context_platform_check_and_visibility_param.sql | sha256=811ce70a2a5c8bee5917f090db650fd38691d9640dea60efe79eb35b0e2999b5
BEGIN;
-- Fix least-privilege context resolution and parameter naming in visibility grant function.
-- 1) Keep security.platform_role_grant inaccessible to talentra_app by checking it via SECURITY DEFINER helper.
CREATE OR REPLACE FUNCTION security.is_platform_admin(p_user_id uuid DEFAULT security.current_user_id())
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, security
AS $$
 SELECT EXISTS(
   SELECT 1
   FROM security.platform_role_grant pg
   JOIN security.role_definition rd ON rd.id = pg.role_definition_id
   WHERE pg.user_account_id = p_user_id
     AND pg.revoked_at IS NULL
     AND rd.role_code = 'platform_admin'
 )
$$;

CREATE OR REPLACE FUNCTION security.set_request_context(p_user_id uuid, p_tenant_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, security
AS $$
BEGIN
 IF p_user_id IS NULL THEN
  RAISE EXCEPTION 'Authenticated user context is required';
 END IF;
 IF p_tenant_id IS NOT NULL
    AND NOT security.is_tenant_member(p_tenant_id, p_user_id)
    AND NOT security.is_candidate_account(p_user_id)
    AND NOT security.is_gig_worker_account(p_user_id)
    AND NOT security.is_platform_admin(p_user_id)
 THEN
  RAISE EXCEPTION 'User is not authorised for requested tenant context';
 END IF;
 PERFORM set_config('app.user_id', p_user_id::text, true);
 PERFORM set_config('app.tenant_id', coalesce(p_tenant_id::text, ''), true);
END
$$;

-- 2) Fix parameter name mismatch (purpose_key -> p_purpose_key) in V015 recruitment.grant_application_visibility.
DROP FUNCTION IF EXISTS recruitment.grant_application_visibility(uuid, uuid, text, timestamptz);

CREATE FUNCTION recruitment.grant_application_visibility(
    p_application_id uuid,
    p_target_tenant_id uuid,
    p_purpose_key text,
    p_expires_at timestamptz DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, recruitment, profile, security
AS $$
DECLARE
 v_candidate_id uuid;
 v_grant_id uuid;
BEGIN
 SELECT a.candidate_profile_id INTO v_candidate_id
 FROM recruitment.application a
 JOIN profile.candidate_profile cp ON cp.id = a.candidate_profile_id
 WHERE a.id = p_application_id
   AND cp.user_account_id = security.current_user_id();
 IF v_candidate_id IS NULL THEN
  RAISE EXCEPTION 'Only the candidate who owns this application can grant visibility';
 END IF;
 IF NOT EXISTS(
   SELECT 1 FROM profile.candidate_tenant_affiliation af
   WHERE af.candidate_profile_id = v_candidate_id
     AND af.tenant_id = p_target_tenant_id
     AND af.affiliation_status_key = 'affiliation_status.active'
 ) THEN
  RAISE EXCEPTION 'Candidate does not have an active affiliation with target tenant';
 END IF;
 IF p_purpose_key NOT IN ('grant_purpose.placement_support', 'grant_purpose.profile_download') THEN
  RAISE EXCEPTION 'Unsupported visibility purpose';
 END IF;
 INSERT INTO recruitment.application_visibility_grant(application_id, tenant_id, purpose_key, expires_at, granted_by)
 VALUES (p_application_id, p_target_tenant_id, p_purpose_key, p_expires_at, security.current_user_id())
 ON CONFLICT (application_id, tenant_id, purpose_key) WHERE revoked_at IS NULL
 DO UPDATE SET expires_at = EXCLUDED.expires_at, granted_at = now(), granted_by = EXCLUDED.granted_by
 RETURNING id INTO v_grant_id;

 INSERT INTO profile.candidate_access_grant(candidate_profile_id, tenant_id, purpose_key, granted_by, expires_at)
 VALUES (v_candidate_id, p_target_tenant_id, p_purpose_key, security.current_user_id(), p_expires_at)
 ON CONFLICT (candidate_profile_id, tenant_id, purpose_key) WHERE revoked_at IS NULL
 DO UPDATE SET expires_at = EXCLUDED.expires_at, granted_at = now(), granted_by = EXCLUDED.granted_by;

 INSERT INTO security.audit_event(actor_user_id, tenant_id, action_code, resource_type, resource_id, metadata)
 VALUES (
   security.current_user_id(),
   p_target_tenant_id,
   'candidate.application.visibility.granted',
   'application',
   p_application_id,
   jsonb_build_object('purpose', p_purpose_key, 'expires_at', p_expires_at)
 );
 RETURN v_grant_id;
END
$$;

REVOKE ALL ON FUNCTION security.is_platform_admin(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION recruitment.grant_application_visibility(uuid, uuid, text, timestamptz) FROM PUBLIC;
DO $$
BEGIN
 IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'talentra_app') THEN
  EXECUTE 'GRANT EXECUTE ON FUNCTION security.is_platform_admin(uuid), recruitment.grant_application_visibility(uuid, uuid, text, timestamptz) TO talentra_app';
 END IF;
END
$$;

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V018', 'V018__fix_request_context_platform_check_and_visibility_param.sql', '811ce70a2a5c8bee5917f090db650fd38691d9640dea60efe79eb35b0e2999b5');
COMMIT;

-- V019__harden_audit_event_tenant_isolation.sql | sha256=14ec5c4804d2c5bd48a24f1a285a113c45421229dc5e306c5d6cee5b5d00993d
BEGIN;
-- Harden security.audit_event with forced row-level security.
-- Prevents cross-tenant audit reads and forged actor/tenant inserts while preserving
-- platform break-glass auditability and immutability.

ALTER TABLE security.audit_event ENABLE ROW LEVEL SECURITY;
ALTER TABLE security.audit_event FORCE ROW LEVEL SECURITY;

-- Tenant-scoped read: only tenant_admin or employer_admin of the matching active tenant.
CREATE POLICY audit_event_tenant_read ON security.audit_event FOR SELECT
 USING (
   tenant_id IS NOT NULL
   AND tenant_id = security.current_tenant_id()
   AND security.is_tenant_member(tenant_id)
   AND (
     security.has_tenant_role(tenant_id, 'tenant_admin')
     OR security.has_tenant_role(tenant_id, 'employer_admin')
   )
 );

-- Platform-level read: only during an active, reasoned break-glass session.
CREATE POLICY audit_event_platform_read ON security.audit_event FOR SELECT
 USING (security.platform_access_active());

-- Context-bound insert: actor must match current_user_id(); tenant_id must match current_tenant_id(),
-- or be NULL only when the authenticated actor is a platform_admin (e.g. break-glass session audit).
CREATE POLICY audit_event_context_insert ON security.audit_event FOR INSERT
 WITH CHECK (
   security.current_user_id() IS NOT NULL
   AND actor_user_id = security.current_user_id()
   AND (
     (tenant_id IS NOT NULL AND tenant_id = security.current_tenant_id())
     OR (tenant_id IS NULL AND security.is_platform_admin(security.current_user_id()))
   )
 );

INSERT INTO public.tal_schema_migration(version, file_name, checksum) VALUES ('V019', 'V019__harden_audit_event_tenant_isolation.sql', '14ec5c4804d2c5bd48a24f1a285a113c45421229dc5e306c5d6cee5b5d00993d');
COMMIT;

