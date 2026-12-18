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
