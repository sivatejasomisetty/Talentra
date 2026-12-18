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
