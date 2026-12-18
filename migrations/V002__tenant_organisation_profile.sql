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
