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
