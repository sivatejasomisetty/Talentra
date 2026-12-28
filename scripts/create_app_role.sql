-- Run once as project/database owner. This role is for the server API, never a browser or public client.
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='talentra_app') THEN
  EXECUTE 'CREATE ROLE talentra_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOBYPASSRLS';
 END IF;
END $$;
DO $$ BEGIN EXECUTE format('GRANT CONNECT ON DATABASE %I TO talentra_app',current_database()); END $$;
GRANT USAGE ON SCHEMA master,identity,security,tenant,organisation,profile,recruitment,sourcing,gig,billing,licensing,communication,integration,analytics,support,learning,community,campus,market TO talentra_app;

-- Revoke default PUBLIC function execution for privileged schemas; grant exact functions to the API role below.
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA security,billing,licensing,gig,recruitment,sourcing FROM PUBLIC;

GRANT SELECT ON master.lookup_value,master.lookup_translation,master.country,master.skill,master.skill_alias TO talentra_app;
GRANT SELECT ON tenant.tenant,tenant.tenant_membership,tenant.tenant_role_grant,security.role_definition TO talentra_app;
GRANT SELECT,INSERT,UPDATE ON tenant.tenant_membership,tenant.tenant_role_grant TO talentra_app;
GRANT SELECT,INSERT,UPDATE ON organisation.organisation,organisation.organisation_membership,organisation.organisation_location TO talentra_app;
GRANT SELECT ON recruitment.job_team_member,recruitment.application_visibility_grant TO talentra_app;
GRANT SELECT ON profile.candidate_access_grant,profile.blocked_party TO talentra_app;

GRANT SELECT,INSERT,UPDATE ON profile.candidate_contact,profile.candidate_education,profile.candidate_experience,
 profile.candidate_skill,profile.candidate_language,profile.candidate_project,profile.resume_document,profile.candidate_tenant_affiliation,
 profile.candidate_access_grant,profile.blocked_party,profile.self_assessment,profile.self_assessment_response,
 profile.job_search_event,profile.candidate_activity_event TO talentra_app;
GRANT SELECT ON profile.resume_template,profile.resume_template_translation,profile.v_candidate_discovery TO talentra_app;
REVOKE ALL ON profile.candidate_profile FROM talentra_app;
GRANT SELECT(id,user_account_id,full_name,headline,summary,current_country_code,current_city_name,total_experience_months,profile_visibility_key,profile_completion_score,preferred_language,profile_status_key,created_at,updated_at,deleted_at) ON profile.candidate_profile TO talentra_app;
GRANT INSERT(user_account_id,full_name,headline,summary,current_country_code,current_city_name,preferred_language) ON profile.candidate_profile TO talentra_app;
GRANT UPDATE(full_name,headline,summary,current_country_code,current_city_name,total_experience_months,profile_visibility_key,profile_completion_score,preferred_language,profile_status_key,updated_at,updated_by) ON profile.candidate_profile TO talentra_app;
GRANT SELECT,INSERT,UPDATE ON recruitment.job_requirement,recruitment.job_team_member,recruitment.job_skill,
 recruitment.job_questionnaire,recruitment.questionnaire_question,recruitment.question_option,
 recruitment.application_answer,recruitment.application_answer_option,recruitment.saved_job,
 recruitment.candidate_referral TO talentra_app;
GRANT SELECT,INSERT ON recruitment.application TO talentra_app;
GRANT UPDATE(application_status_key,cover_note,row_version,updated_at,updated_by)
 ON recruitment.application TO talentra_app;
GRANT SELECT ON recruitment.application_status_event TO talentra_app;
GRANT SELECT ON recruitment.application_visibility_grant TO talentra_app;
GRANT SELECT,INSERT ON recruitment.profile_access_event TO talentra_app;
GRANT SELECT,INSERT,UPDATE ON sourcing.sourcing_request,sourcing.consultant_engagement,sourcing.sourced_candidate,sourcing.outreach_event TO talentra_app;
GRANT SELECT,INSERT,UPDATE ON gig.gig_worker_profile,gig.gig_service_offering,gig.worker_availability,
 gig.worker_list_entry,gig.gig_rating TO talentra_app;
REVOKE INSERT,UPDATE,DELETE ON gig.external_fulfilment_reference FROM talentra_app;
GRANT SELECT ON gig.external_fulfilment_reference TO talentra_app;
GRANT SELECT ON gig.gig_request,gig.gig_application,gig.gig_assignment TO talentra_app;
GRANT INSERT(tenant_id,requester_organisation_id,public_id,title,description,service_category_key,request_status_key,
 start_at,end_at,capacity,pricing_type_key,price_amount,currency_code,external_fulfilment_required,created_by)
 ON gig.gig_request TO talentra_app;
GRANT UPDATE(title,description,service_category_key,request_status_key,start_at,end_at,capacity,pricing_type_key,
 price_amount,currency_code,external_fulfilment_required,updated_at) ON gig.gig_request TO talentra_app;
GRANT INSERT(tenant_id,gig_request_id,gig_worker_profile_id,cover_note) ON gig.gig_application TO talentra_app;
GRANT SELECT ON billing.wallet,billing.wallet_ledger_entry,billing.payment_order,billing.invoice,billing.refund,
 billing.subscription_plan,licensing.licence,licensing.subscription_period,licensing.seat_allocation TO talentra_app;
GRANT SELECT,INSERT,UPDATE ON communication.notification_preference,support.support_ticket TO talentra_app;
GRANT SELECT ON communication.notification_delivery,support.faq_article TO talentra_app;
GRANT SELECT ON analytics.v_application_pipeline,analytics.v_job_funnel,analytics.v_gig_request_capacity TO talentra_app;
GRANT SELECT,INSERT,UPDATE ON campus.academic_department,campus.academic_program,campus.academic_batch,
 campus.placement_drive,campus.placement_eligibility TO talentra_app;
GRANT SELECT ON market.salary_benchmark,market.company_rating,market.trending_snapshot TO talentra_app;
GRANT SELECT,INSERT ON identity.consent_record TO talentra_app;
GRANT SELECT,INSERT ON security.audit_event TO talentra_app;
GRANT INSERT ON security.error_event TO talentra_app;
GRANT SELECT ON learning.course_catalog,learning.course_enrolment,community.community_post,community.community_reaction TO talentra_app;
GRANT INSERT,UPDATE ON learning.course_enrolment,community.community_post,community.community_reaction TO talentra_app;

GRANT EXECUTE ON FUNCTION security.set_request_context(uuid,uuid),security.current_user_id(),security.current_tenant_id(),
 security.is_tenant_member(uuid,uuid),security.has_tenant_role(uuid,text,uuid),security.is_assigned_job_member(uuid,uuid,uuid),
 security.resolve_external_identity(text,text),
 security.has_candidate_grant(uuid,uuid,text),security.is_blocked_from_candidate(uuid,uuid),security.is_candidate_account(uuid),
 security.is_gig_worker_account(uuid),security.owns_candidate_profile(uuid,uuid),security.can_access_candidate_profile(uuid),
 security.is_platform_admin(uuid),security.platform_access_active(),security.open_platform_access(text,text),security.close_platform_access(),security.is_consultant_engaged_for_job(uuid,uuid,uuid),
 billing.debit_wallet(uuid,numeric,text,text,uuid,text,text),
 licensing.allocate_seat(uuid,uuid,uuid,uuid),licensing.open_user_session(uuid,uuid,bpchar,text,text,inet,text),
 gig.accept_gig_application(uuid,uuid),sourcing.respond_to_engagement(uuid,boolean) TO talentra_app;

DO $$ BEGIN
 IF to_regprocedure('security.my_workspaces(text)') IS NOT NULL THEN
  GRANT EXECUTE ON FUNCTION security.my_workspaces(text) TO talentra_app;
 END IF;
 IF to_regprocedure('profile.edit_private_phone(text,uuid,bigint,text,text)') IS NOT NULL THEN
  REVOKE INSERT,UPDATE,DELETE ON profile.candidate_contact FROM talentra_app;
  GRANT INSERT(candidate_profile_id,contact_type_key,contact_value,is_primary,visibility_key,phone_country_code),
        UPDATE(contact_type_key,contact_value,is_primary,visibility_key,phone_country_code)
        ON profile.candidate_contact TO talentra_app;
  REVOKE INSERT,UPDATE,DELETE ON profile.candidate_activity_event FROM talentra_app;
  GRANT EXECUTE ON FUNCTION profile.edit_private_phone(text,uuid,bigint,text,text) TO talentra_app;
 END IF;
 IF to_regprocedure('gig.decide_application(uuid,text,uuid)') IS NOT NULL THEN
  GRANT EXECUTE ON FUNCTION gig.decide_application(uuid,text,uuid),gig.worker_shift(uuid) TO talentra_app;
 END IF;
 IF to_regprocedure('recruitment.attach_screening_form(uuid,jsonb)') IS NOT NULL THEN
  GRANT EXECUTE ON FUNCTION recruitment.attach_screening_form(uuid,jsonb) TO talentra_app;
 END IF;
 IF to_regprocedure('campus.student_permissions()') IS NOT NULL THEN
  REVOKE EXECUTE ON FUNCTION recruitment.grant_application_visibility(uuid,uuid,text,timestamptz) FROM talentra_app;
  GRANT EXECUTE ON FUNCTION campus.student_permissions(),
    campus.share_application(uuid,integer,uuid,timestamptz),
    campus.revoke_placement_access(uuid,timestamptz) TO talentra_app;
 ELSE
  GRANT EXECUTE ON FUNCTION recruitment.grant_application_visibility(uuid,uuid,text,timestamptz) TO talentra_app;
 END IF;
END $$;

-- Wallet credits are deliberately not granted to the general API role. Expose them only through a separately verified payment-webhook worker.
-- The app role does not own any table, cannot bypass RLS, and cannot mutate append-only history/ledgers directly.
REVOKE UPDATE,DELETE ON billing.wallet_ledger_entry,security.audit_event,security.error_event,
 recruitment.application_status_event,identity.consent_record,gig.gig_assignment FROM talentra_app;
REVOKE SELECT,UPDATE,DELETE ON security.error_event FROM talentra_app;
REVOKE UPDATE,DELETE ON sourcing.outreach_event FROM talentra_app;
REVOKE INSERT,UPDATE,DELETE ON gig.gig_assignment FROM talentra_app;
REVOKE UPDATE ON gig.gig_application FROM talentra_app;
REVOKE INSERT,UPDATE,DELETE ON communication.notification_delivery,integration.outbox_event,integration.inbox_event,
 licensing.registered_device,licensing.user_session,billing.wallet,billing.wallet_ledger_entry FROM talentra_app;
REVOKE UPDATE(accepted_count) ON gig.gig_request FROM talentra_app;

-- Permit the database owner running the smoke/RLS scripts to SET ROLE talentra_app.
GRANT talentra_app TO CURRENT_USER;
