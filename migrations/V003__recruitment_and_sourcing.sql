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
