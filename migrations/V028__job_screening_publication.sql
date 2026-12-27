-- Only the job creator may add a screening form, in the publication
-- transaction. The runtime role receives no new direct table privileges.
CREATE FUNCTION recruitment.attach_screening_form(p_job uuid, p_questions jsonb)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
    form_id uuid;
    item jsonb;
    position_no integer := 0;
    question uuid;
    kind text;
    labels jsonb;
BEGIN
    PERFORM 1 FROM recruitment.job_requirement j
    JOIN organisation.organisation o ON (o.id,o.tenant_id)=(j.organisation_id,j.tenant_id)
    WHERE j.id=p_job AND j.tenant_id=security.current_tenant_id()
      AND j.created_by=security.current_user_id()
      AND j.created_at=transaction_timestamp() AND j.published_at=transaction_timestamp()
      AND j.xmin=pg_current_xact_id()::xid
      AND j.job_status_key='job_status.published' AND j.deleted_at IS NULL
      AND security.is_tenant_member(j.tenant_id) AND security.has_tenant_role(j.tenant_id,'tenant_admin')
      AND o.verification_status_key='verification_status.verified'
      AND o.organisation_type_key='organisation_type.employer' AND o.deleted_at IS NULL
      AND EXISTS (
          SELECT FROM recruitment.job_team_member tm
          JOIN organisation.organisation_membership m
            ON (m.tenant_id,m.organisation_id,m.user_account_id)=(j.tenant_id,j.organisation_id,tm.user_account_id)
          WHERE tm.job_requirement_id=j.id AND tm.tenant_id=j.tenant_id AND tm.revoked_at IS NULL
            AND tm.member_role_key='job_member_role.recruiter'
            AND m.organisation_role_key='organisation_role.recruiter'
            AND m.membership_status_key='membership_status.active'
            AND security.is_tenant_member(j.tenant_id,m.user_account_id)
            AND security.has_tenant_role(j.tenant_id,'recruiter',m.user_account_id)
      )
      AND NOT EXISTS (SELECT FROM recruitment.job_questionnaire f WHERE f.job_requirement_id=j.id)
      AND NOT EXISTS (SELECT FROM recruitment.application a WHERE a.job_requirement_id=j.id)
    FOR UPDATE OF j;
    IF NOT FOUND THEN RETURN NULL; END IF;

    IF jsonb_typeof(p_questions) IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
    IF jsonb_array_length(p_questions) NOT BETWEEN 1 AND 20 THEN RETURN NULL; END IF;
    IF EXISTS (SELECT FROM jsonb_array_elements(p_questions) q
               GROUP BY lower(btrim(q->>'prompt')) HAVING count(*)>1)
    THEN RETURN NULL; END IF;

    -- Validate the entire payload before inserting the first row.
    FOR item IN SELECT value FROM jsonb_array_elements(p_questions) LOOP
        kind := item->>'type';
        labels := item->'options';
        IF jsonb_typeof(item->'prompt') IS DISTINCT FROM 'string'
           OR length(btrim(item->>'prompt')) NOT BETWEEN 1 AND 500
           OR kind IS NULL OR kind NOT IN ('text','boolean','single_choice','multiple_choice')
           OR jsonb_typeof(item->'required') IS DISTINCT FROM 'boolean'
           OR jsonb_typeof(labels) IS DISTINCT FROM 'array'
        THEN RETURN NULL; END IF;
        IF kind IN ('text','boolean') THEN
            IF jsonb_array_length(labels)<>0 THEN RETURN NULL; END IF;
        ELSIF jsonb_array_length(labels) NOT BETWEEN 2 AND 20
              OR EXISTS (SELECT FROM jsonb_array_elements(labels) WHERE jsonb_typeof(value)<>'string')
              OR EXISTS (SELECT FROM jsonb_array_elements_text(labels) WHERE length(btrim(value)) NOT BETWEEN 1 AND 500)
              OR EXISTS (SELECT FROM jsonb_array_elements_text(labels) GROUP BY lower(btrim(value)) HAVING count(*)>1)
        THEN RETURN NULL; END IF;
    END LOOP;

    INSERT INTO recruitment.job_questionnaire(job_requirement_id,title,is_required)
    VALUES (p_job,'Screening questions',false) RETURNING id INTO form_id;
    FOR item IN SELECT value FROM jsonb_array_elements(p_questions) LOOP
        position_no := position_no+1;
        INSERT INTO recruitment.questionnaire_question(
            questionnaire_id,question_text,question_type_key,display_order,is_required)
        VALUES(form_id,btrim(item->>'prompt'),'question_type.'||(item->>'type'),
               position_no,(item->>'required')::boolean) RETURNING id INTO question;
        INSERT INTO recruitment.question_option(question_id,option_text,display_order)
        SELECT question,btrim(label),ord::integer
        FROM jsonb_array_elements_text(item->'options') WITH ORDINALITY AS opts(label,ord);
    END LOOP;
    INSERT INTO security.audit_event(actor_user_id,tenant_id,action_code,resource_type,resource_id,metadata)
    VALUES (security.current_user_id(),security.current_tenant_id(),'job.screening.published',
            'job_questionnaire',form_id,jsonb_build_object('job',p_job,'questions',position_no));
    RETURN position_no;
END
$$;
REVOKE ALL ON FUNCTION recruitment.attach_screening_form(uuid,jsonb) FROM PUBLIC;
DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='talentra_app') THEN
        GRANT EXECUTE ON FUNCTION recruitment.attach_screening_form(uuid,jsonb) TO talentra_app;
    END IF;
END $$;

-- V014 checks ownership of the application. Also bind the submitted
-- question to that application's job, even if two jobs share a tenant.
CREATE POLICY answer_question_matches_job ON recruitment.application_answer
AS RESTRICTIVE FOR INSERT WITH CHECK (
    EXISTS (
        SELECT FROM recruitment.application a
        JOIN recruitment.job_questionnaire f ON f.job_requirement_id=a.job_requirement_id
        JOIN recruitment.questionnaire_question q ON q.questionnaire_id=f.id
        WHERE a.id=application_answer.application_id AND q.id=application_answer.question_id
          AND a.tenant_id=security.current_tenant_id()
    )
);

-- An application shared for placement reporting does not share private
-- responses. V014's answer-option policy also requires the answer to be visible.
CREATE POLICY answer_owner_or_hiring_team ON recruitment.application_answer
AS RESTRICTIVE FOR SELECT USING (
    security.platform_access_active() OR EXISTS (
        SELECT FROM recruitment.application a
        WHERE a.id=application_answer.application_id AND a.tenant_id=security.current_tenant_id()
          AND (security.owns_candidate_profile(a.candidate_profile_id) OR (
              security.has_candidate_grant(a.candidate_profile_id,a.tenant_id,'grant_purpose.job_application')
              AND NOT security.is_blocked_from_candidate(a.candidate_profile_id)
              AND security.can_access_candidate_profile(a.candidate_profile_id)
              AND (security.has_tenant_role(a.tenant_id,'tenant_admin')
                   OR security.has_tenant_role(a.tenant_id,'employer_admin')
                   OR (security.has_tenant_role(a.tenant_id,'recruiter')
                       AND security.is_assigned_job_member(a.job_requirement_id,a.tenant_id)))
          ))
    )
);
