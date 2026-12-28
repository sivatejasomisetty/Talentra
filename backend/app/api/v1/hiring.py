"""Narrow workspace operations. Identity is always resolved by the session dependency."""
import json
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Query
from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.auth.dependencies import CANDIDATE_SESSION, STAFF_SESSION
from app.core.exceptions import AppError

router = APIRouter(tags=["hiring"])


class Input(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)


class Profile(Input):
    full_name: str = Field(min_length=1, max_length=150)
    headline: str = Field(max_length=200)
    summary: str = Field(max_length=5000)


class Version(Input):
    row_version: int = Field(gt=0, strict=True)


class Decision(Version):
    stage: Literal["screening", "shortlisted", "interview", "offered", "joined", "rejected"]


class Submission(Input):
    cover_note: str = Field(default="", max_length=3000)


class Answer(Input):
    question_id: UUID
    value: str = Field(default="", max_length=3000)
    options: list[UUID] = Field(default_factory=list, max_length=100)


class JobSubmission(Submission):
    answers: list[Answer] = Field(default_factory=list, max_length=100)


def required(result, message="Record unavailable", code=404):
    row = result.mappings().one_or_none()
    if row is None:
        raise AppError(code, "conflict" if code == 409 else "not_found", message)
    return dict(row)


def audit(session, action, resource, record):
    session.execute(text("""
        INSERT INTO security.audit_event(actor_user_id,tenant_id,action_code,resource_type,resource_id)
        VALUES (security.current_user_id(),security.current_tenant_id(),:action,:resource,:record)
    """), {"action": action, "resource": resource, "record": record})


def rows(session, sql, params):
    return [dict(r) for r in session.execute(text(sql), params).mappings().all()]


class Workspace(BaseModel):
    id: UUID
    tenant_name: str


class WorkspaceList(BaseModel):
    available: bool
    workspaces: list[Workspace]


@router.get("/me/workspaces", response_model=WorkspaceList)
def my_workspaces(
    role: Literal["recruiter", "employer_admin", "tenant_admin", "placement_officer",
                  "consultant", "billing_admin"],
    session: Session = STAFF_SESSION,
):
    """List only the authenticated person's matching grants in the personal context."""
    if not session.execute(text(
        "SELECT to_regprocedure('security.my_workspaces(text)') IS NOT NULL"
    )).scalar_one():
        return {"available": False, "workspaces": []}
    return {"available": True, "workspaces": rows(session, """
        SELECT id, tenant_name FROM security.my_workspaces(:role) ORDER BY tenant_name, id
    """, {"role": role})}


@router.get("/tenants")
def selected_workspace(session: Session = STAFF_SESSION):
    # RLS only permits the verified current membership.
    return rows(session, """
        SELECT id,tenant_name FROM tenant.tenant
        WHERE id=security.current_tenant_id() AND deleted_at IS NULL
          AND tenant_status_key='tenant_status.active' AND security.is_tenant_member(id)
    """, {})


@router.get("/candidates/me")
def profile(session: Session = STAFF_SESSION):
    return required(session.execute(text("""
        SELECT full_name,headline,summary,updated_at FROM profile.candidate_profile
        WHERE user_account_id=security.current_user_id() AND deleted_at IS NULL
    """)))


@router.patch("/candidates/me")
def edit_profile(body: Profile, session: Session = STAFF_SESSION):
    return required(session.execute(text("""
        UPDATE profile.candidate_profile SET full_name=:full_name,
          headline=nullif(:headline,''),summary=nullif(:summary,''),
          updated_at=clock_timestamp(), updated_by=security.current_user_id()
        WHERE user_account_id=security.current_user_id() AND deleted_at IS NULL
        RETURNING full_name,headline,summary,updated_at
    """), body.model_dump()))


class PhoneEdit(Input):
    action: Literal["save", "remove"]
    contact_id: UUID | None = None
    row_version: int | None = Field(default=None, strict=True, gt=0, le=9223372036854775807)
    country: str | None = Field(default=None, pattern="^[A-Z]{2}$")
    number: str | None = Field(default=None, pattern=r"^[+][1-9][0-9]{7,14}$", repr=False)

    @model_validator(mode="after")
    def check_operation(self):
        if (self.contact_id is None) != (self.row_version is None):
            raise ValueError("Contact ID and version must be paired")
        if self.action == "remove":
            if self.contact_id is None or self.country is not None or self.number is not None:
                raise ValueError("Removal requires just the current contact and version")
        elif not self.country or not self.number or (self.country == "IN" and not self.number.startswith("+91")):
            raise ValueError("Check the country and international number")
        return self


def phone_enabled(session):
    return session.execute(text("""
        SELECT to_regprocedure('profile.edit_private_phone(text,uuid,bigint,text,text)') IS NOT NULL
    """)).scalar_one() is True


@router.get("/candidates/me/phone")
def private_phone(session: Session = STAFF_SESSION):
    if not phone_enabled(session):
        return {"available": False}
    return required(session.execute(text("""
        SELECT true AS available,
            (SELECT jsonb_agg(jsonb_build_object('code',country_code,'name',country_name)
                               ORDER BY country_name,country_code)
             FROM master.country WHERE is_active) AS countries,
            CASE WHEN c.id IS NOT NULL THEN jsonb_build_object(
                'contact_id',c.id,'row_version',c.row_version,'country',c.phone_country_code,
                'ending',right(c.contact_value,4),'verified',c.is_verified,
                'private',c.visibility_key='visibility.private') END AS phone
        FROM profile.candidate_profile p
        LEFT JOIN profile.candidate_contact c ON c.candidate_profile_id=p.id
          AND c.contact_type_key='contact_type.phone' AND c.is_primary
        WHERE p.user_account_id=security.current_user_id() AND p.deleted_at IS NULL
          AND p.profile_status_key='profile_status.active'
    """)))


@router.post("/candidates/me/phone")
def edit_phone(body: PhoneEdit, session: Session = STAFF_SESSION):
    if not phone_enabled(session):
        raise AppError(503, "phone_unavailable", "Phone editing requires V030")
    status = session.execute(text("""
        SELECT profile.edit_private_phone(:action,:contact_id,:row_version,:country,:number)
    """), body.model_dump()).scalar_one()
    if status not in ("added", "updated", "removed", "unchanged"):
        raise AppError(409, "conflict", "Refresh the contact and check the selected country")
    return {"status": status}


OPEN_JOB = """
    FROM recruitment.job_requirement j
    JOIN profile.candidate_profile p ON p.user_account_id=security.current_user_id()
      AND p.deleted_at IS NULL AND p.profile_status_key='profile_status.active'
    WHERE j.tenant_id=security.current_tenant_id() AND j.deleted_at IS NULL
      AND j.job_status_key='job_status.published' AND j.published_at<=now()
      AND (j.application_deadline IS NULL OR j.application_deadline>=now())
      AND NOT EXISTS (SELECT FROM profile.blocked_party b
          WHERE b.candidate_profile_id=p.id AND b.blocked_organisation_id=j.organisation_id
          AND b.revoked_at IS NULL)
"""
QUESTIONNAIRE = """EXISTS (SELECT FROM recruitment.job_questionnaire q
    WHERE q.job_requirement_id=j.id AND (q.is_required OR EXISTS (
        SELECT FROM recruitment.questionnaire_question qq WHERE qq.questionnaire_id=q.id AND qq.is_required)))"""


def screening_forms(job_column):
    # job_column is a fixed SQL identifier supplied by the two statements below.
    return f"""coalesce((
        SELECT jsonb_agg(jsonb_build_object('id',f.id,'title',f.title,'required',f.is_required,
          'questions',coalesce((
            SELECT jsonb_agg(jsonb_build_object('id',q.id,'prompt',q.question_text,
              'required',q.is_required,'type',split_part(q.question_type_key,'.',2),
              'options',coalesce((
                SELECT jsonb_agg(jsonb_build_object('id',o.id,'label',o.option_text) ORDER BY o.display_order)
                FROM recruitment.question_option o WHERE o.question_id=q.id
              ),'[]'::jsonb)) ORDER BY q.display_order)
            FROM recruitment.questionnaire_question q WHERE q.questionnaire_id=f.id
          ),'[]'::jsonb)) ORDER BY f.created_at,f.id)
        FROM recruitment.job_questionnaire f WHERE f.job_requirement_id={job_column}
    ),'[]'::jsonb) AS forms"""


def validate_answers(forms, answers):
    def invalid():
        raise AppError(422, "invalid_answers", "Check all required questions and selected options")

    supplied = {str(a.question_id): a for a in answers}
    if len(supplied) != len(answers):
        invalid()
    for form in forms:
        answered = False
        for question in form["questions"]:
            answer = supplied.pop(question["id"], None)
            if answer is None:
                if question["required"]:
                    invalid()
                continue
            kind = question["type"]
            if kind in ("text", "boolean"):
                if answer.options or not answer.value:
                    invalid()
                if kind == "boolean" and answer.value not in ("true", "false"):
                    invalid()
            elif kind in ("single_choice", "multiple_choice"):
                ids = {str(key) for key in answer.options}
                if answer.value or not ids or len(ids) != len(answer.options):
                    invalid()
                if kind == "single_choice" and len(ids) != 1:
                    invalid()
                if not ids.issubset({o["id"] for o in question["options"]}):
                    invalid()
            else:
                invalid()
            answered = True
        if form["required"] and not answered:
            invalid()
    if supplied:
        invalid()


def save_answers(session, application, answers):
    if not answers:
        return
    params = {"application": application,
              "answers": json.dumps([a.model_dump(mode="json") for a in answers])}
    saved = session.execute(text("""
        INSERT INTO recruitment.application_answer(application_id,question_id,answer_text)
        SELECT :application,r.question_id,nullif(r.value,'')
        FROM jsonb_to_recordset(CAST(:answers AS jsonb)) AS r(question_id uuid,value text)
        RETURNING question_id
    """), params).all()
    if len(saved) != len(answers):
        raise AppError(409, "conflict", "Questionnaire changed")
    options = sum(len(a.options) for a in answers)
    if options:
        # A separate statement lets the option RLS policy see the answer rows.
        selected = session.execute(text("""
            INSERT INTO recruitment.application_answer_option(application_answer_id,question_option_id,question_id)
            SELECT a.id,picked.id,a.question_id
            FROM jsonb_to_recordset(CAST(:answers AS jsonb)) AS r(question_id uuid,options uuid[])
            JOIN recruitment.application_answer a ON a.question_id=r.question_id AND a.application_id=:application
            CROSS JOIN LATERAL unnest(r.options) AS picked(id)
            RETURNING question_option_id
        """), params).all()
        if len(selected) != options:
            raise AppError(409, "conflict", "Question options changed")



JOB = f"""SELECT j.id,j.title,j.city_name,j.employment_type_key,j.application_deadline,
    j.positions_available, {QUESTIONNAIRE} AS questionnaire,
    EXISTS(SELECT FROM recruitment.application a WHERE a.job_requirement_id=j.id
        AND a.candidate_profile_id=p.id) AS applied"""


@router.get("/jobs")
def jobs(q: str = Query("", max_length=100), offset: int = Query(0, ge=0),
         session: Session = CANDIDATE_SESSION):
    return rows(session, JOB + OPEN_JOB + """
        AND strpos(lower(concat_ws(' ',j.title,j.city_name)),lower(:query))>0
        ORDER BY j.published_at DESC,j.id LIMIT 25 OFFSET :offset
    """, {"query": q.strip(), "offset": offset})


@router.get("/jobs/{job_id}")
def detail(job_id: UUID, session: Session = CANDIDATE_SESSION):
    return required(session.execute(text(JOB + ",j.description, " + screening_forms("j.id") + OPEN_JOB + " AND j.id=:job"),
                                    {"job": job_id}))


@router.post("/jobs/{job_id}/applications", status_code=201)
def apply(job_id: UUID, body: JobSubmission, session: Session = CANDIDATE_SESSION):
    # A concurrent submission is resolved by the unique application constraints.
    # Read the form definition in the same statement snapshot as the application.
    # A validation failure rolls back the application, its events and all answers.
    result = required(session.execute(text("""
        INSERT INTO recruitment.application
          (tenant_id,job_requirement_id,candidate_profile_id,cover_note,created_by,updated_by)
        SELECT j.tenant_id,j.id,p.id,nullif(:note,''),security.current_user_id(),security.current_user_id()
    """ + OPEN_JOB + """ AND j.id=:job
        ON CONFLICT DO NOTHING RETURNING id,submitted_at,row_version,
    """ + screening_forms("application.job_requirement_id")), {"job": job_id, "note": body.cover_note}),
        "Job unavailable or already applied. Refresh your applications.", 409)
    validate_answers(result.pop("forms"), body.answers)
    save_answers(session, result["id"], body.answers)
    audit(session, "application.submitted", "application", result["id"])
    return result



@router.get("/applications/me")
def my_applications(offset: int = Query(0, ge=0), session: Session = CANDIDATE_SESSION):
    return rows(session, """
        SELECT a.id,a.row_version,a.submitted_at,j.title,
               split_part(a.application_status_key,'.',2) AS stage
        FROM recruitment.application a
        JOIN profile.candidate_profile p ON p.id=a.candidate_profile_id
        LEFT JOIN recruitment.job_requirement j ON (j.id,j.tenant_id)=(a.job_requirement_id,a.tenant_id)
          AND j.deleted_at IS NULL
        WHERE a.tenant_id=security.current_tenant_id()
          AND p.user_account_id=security.current_user_id() AND p.deleted_at IS NULL
        ORDER BY a.submitted_at DESC,a.id LIMIT 25 OFFSET :offset
    """, {"offset": offset})


@router.post("/applications/{application_id}/withdraw")
def withdraw(application_id: UUID, body: Version, session: Session = CANDIDATE_SESSION):
    result = required(session.execute(text("""
        UPDATE recruitment.application a SET application_status_key='application_status.withdrawn',
            row_version=a.row_version+1,updated_at=now(),updated_by=security.current_user_id()
        WHERE a.id=:id AND a.tenant_id=security.current_tenant_id() AND a.row_version=:version
          AND security.owns_candidate_profile(a.candidate_profile_id)
          AND a.application_status_key IN ('application_status.applied','application_status.screening',
            'application_status.shortlisted','application_status.interview','application_status.offered')
        RETURNING id,row_version
    """), {"id": application_id, "version": body.row_version}), "Application changed or unavailable.", 409)
    audit(session, "application.withdrawn", "application", result["id"])
    return result



ASSIGNED = """
    j.tenant_id=security.current_tenant_id() AND j.deleted_at IS NULL
    AND security.has_tenant_role(j.tenant_id,'recruiter')
    AND security.is_assigned_job_member(j.id,j.tenant_id)
    AND EXISTS (SELECT FROM organisation.organisation_membership om
        WHERE om.tenant_id=j.tenant_id AND om.organisation_id=j.organisation_id
        AND om.user_account_id=security.current_user_id()
        AND om.membership_status_key='membership_status.active'
        AND om.organisation_role_key='organisation_role.recruiter')
"""
VISIBLE = """
    security.has_candidate_grant(a.candidate_profile_id,a.tenant_id,'grant_purpose.job_application')
    AND NOT security.is_blocked_from_candidate(a.candidate_profile_id)
    AND security.can_access_candidate_profile(a.candidate_profile_id)
"""


@router.get("/recruiter/jobs")
def assigned_jobs(offset: int = Query(0, ge=0), session: Session = STAFF_SESSION):
    return rows(session, """
        SELECT j.id,j.title,j.city_name,j.positions_available,
            split_part(j.job_status_key,'.',2) AS stage
        FROM recruitment.job_requirement j WHERE """ + ASSIGNED + """
        ORDER BY j.created_at DESC,j.id LIMIT 25 OFFSET :offset
    """, {"offset": offset})


QUEUE_ROWS = """
        SELECT a.id,a.row_version,a.submitted_at,split_part(a.application_status_key,'.',2) AS stage,
               p.headline
        FROM recruitment.application a
        JOIN recruitment.job_requirement j ON (j.id,j.tenant_id)=(a.job_requirement_id,a.tenant_id)
        JOIN profile.candidate_profile p ON p.id=a.candidate_profile_id AND p.deleted_at IS NULL
        WHERE j.id=:job AND """ + ASSIGNED + " AND " + VISIBLE + """
"""


@router.get("/recruiter/jobs/{job_id}/applications")
def queue(job_id: UUID, offset: int = Query(0, ge=0), session: Session = STAFF_SESSION):
    return rows(session, QUEUE_ROWS + " ORDER BY a.submitted_at DESC,a.id LIMIT 25 OFFSET :offset",
                {"job": job_id, "offset": offset})


QueueFilter = Literal["all", "aged", "applied", "screening", "shortlisted", "interview",
                      "offered", "joined", "rejected", "withdrawn"]


@router.get("/recruiter/jobs/{job_id}/pipeline")
def pipeline(job_id: UUID, offset: int = Query(0, ge=0), focus: QueueFilter = "all",
             session: Session = STAFF_SESSION):
    # Count the visible job once, before filtering or pagination. Both the
    # selected rows and all counts must use the same PostgreSQL snapshot.
    result = session.execute(text("""
        WITH visible AS MATERIALIZED (
    """ + QUEUE_ROWS + """
        ), summary AS (
            SELECT stage, count(*) AS n,
                count(*) FILTER (WHERE stage='applied'
                  AND submitted_at <= statement_timestamp()-interval '168 hours') AS aged
            FROM visible GROUP BY stage
        ), selected AS (
            SELECT * FROM visible
            WHERE CAST(:focus AS text)='all' OR stage=:focus
               OR (:focus='aged' AND stage='applied'
                   AND submitted_at <= statement_timestamp()-interval '168 hours')
            ORDER BY submitted_at DESC,id LIMIT 25 OFFSET :offset
        )
        SELECT j.id AS job_id, j.tenant_id, statement_timestamp() AS as_of,
            split_part(j.job_status_key,'.',2) AS job_stage,
            CAST(:focus AS text) AS focus, CAST(:offset AS bigint) AS page_offset,
            (SELECT count(*) FROM visible) AS total,
            coalesce((SELECT jsonb_object_agg(stage,n) FROM summary),'{}'::jsonb) AS counts,
            coalesce((SELECT sum(aged)::bigint FROM summary),0) AS aged,
            coalesce((SELECT jsonb_agg(s ORDER BY s.submitted_at DESC,s.id)
                      FROM selected s),'[]'::jsonb) AS items
        FROM recruitment.job_requirement j WHERE j.id=:job AND """ + ASSIGNED),
        {"job": job_id, "offset": offset, "focus": focus})
    return required(result)


@router.post("/recruiter/jobs/{job_id}/applications/{application_id}/review")
def review(job_id: UUID, application_id: UUID, body: Version, session: Session = STAFF_SESSION):
    # Keep free text out of the queue and logs. Every reveal rechecks access
    # and records an audit entry before the transaction can return the answers.
    result = required(session.execute(text("""
        SELECT a.id,a.row_version,a.cover_note,coalesce((
            SELECT jsonb_agg(jsonb_build_object(
                'prompt',q.question_text,'type',split_part(q.question_type_key,'.',2),
                'value',aa.answer_text,'options',coalesce((
                    SELECT jsonb_agg(o.option_text ORDER BY o.display_order)
                    FROM recruitment.application_answer_option picked
                    JOIN recruitment.question_option o
                      ON (o.id,o.question_id)=(picked.question_option_id,picked.question_id)
                    WHERE picked.application_answer_id=aa.id AND picked.question_id=q.id
                ),'[]'::jsonb)
            ) ORDER BY f.created_at,f.id,q.display_order)
            FROM recruitment.application_answer aa
            JOIN recruitment.questionnaire_question q ON q.id=aa.question_id
            JOIN recruitment.job_questionnaire f ON f.id=q.questionnaire_id
            WHERE aa.application_id=a.id AND f.job_requirement_id=j.id
        ),'[]'::jsonb) AS answers
        FROM recruitment.application a
        JOIN recruitment.job_requirement j ON (j.id,j.tenant_id)=(a.job_requirement_id,a.tenant_id)
        JOIN profile.candidate_profile p ON p.id=a.candidate_profile_id AND p.deleted_at IS NULL
        WHERE j.id=:job AND a.id=:application AND a.row_version=:version
          AND a.application_status_key<>'application_status.withdrawn'
          AND p.user_account_id<>security.current_user_id()
          AND """ + ASSIGNED + " AND " + VISIBLE), {
              "job": job_id, "application": application_id, "version": body.row_version
          }), "Application changed or access ended. Refresh the queue.", 409)
    audit(session, "application.screening.reviewed", "application", application_id)
    return result


NEXT = {
    "applied": ("screening", "shortlisted", "rejected"),
    "screening": ("shortlisted", "interview", "rejected"),
    "shortlisted": ("interview", "rejected"),
    "interview": ("offered", "rejected"),
    "offered": ("joined", "rejected"),
}


@router.patch("/recruiter/jobs/{job_id}/applications/{application_id}")
def decide(job_id: UUID, application_id: UUID, body: Decision, session: Session = STAFF_SESSION):
    params = {"job": job_id, "id": application_id, "version": body.row_version,
              "stage": "application_status." + body.stage,
              "previous": ["application_status." + k for k,v in NEXT.items() if body.stage in v]}
    if body.stage == "joined":
        # Serialize capacity decisions through this API before the count snapshot.
        required(session.execute(text("""
            SELECT pg_advisory_xact_lock(26002,hashtext(j.id::text)) AS locked
            FROM recruitment.job_requirement j WHERE j.id=:job AND """ + ASSIGNED), params))
    result = required(session.execute(text("""
        UPDATE recruitment.application a
        SET application_status_key=:stage,row_version=a.row_version+1,
            updated_by=security.current_user_id(),updated_at=now()
        FROM recruitment.job_requirement j
        WHERE (a.job_requirement_id,a.tenant_id)=(j.id,j.tenant_id)
          AND a.id=:id AND j.id=:job AND a.row_version=:version
          AND a.application_status_key=ANY(:previous)
          AND j.job_status_key='job_status.published'
          AND EXISTS (SELECT FROM profile.candidate_profile p WHERE p.id=a.candidate_profile_id
                      AND p.deleted_at IS NULL AND p.user_account_id<>security.current_user_id())
          AND """ + ASSIGNED + " AND " + VISIBLE + """
          AND (:stage <> 'application_status.joined' OR j.positions_available > (
              SELECT count(*) FROM recruitment.application x WHERE x.job_requirement_id=j.id
                AND x.tenant_id=j.tenant_id AND x.application_status_key='application_status.joined'))
        RETURNING a.id,a.row_version,split_part(a.application_status_key,'.',2) AS stage
    """), params), "Refresh the queue. Check access, stage, version and remaining positions.", 409)
    audit(session, "application.stage." + body.stage, "application", result["id"])
    return result

# RLS exposes other people's organisation mappings only to tenant administrators.
# Refuse unmapped and unverified assignments rather than granting wider reads.
TEAM = """
    FROM organisation.organisation o
    JOIN organisation.organisation_membership m ON
        (m.tenant_id,m.organisation_id)=(o.tenant_id,o.id)
    WHERE o.tenant_id=security.current_tenant_id() AND o.deleted_at IS NULL
      AND o.verification_status_key='verification_status.verified'
      AND o.organisation_type_key='organisation_type.employer'
      AND m.organisation_role_key='organisation_role.recruiter'
      AND m.membership_status_key='membership_status.active'
      AND security.is_tenant_member(o.tenant_id,m.user_account_id)
      AND security.has_tenant_role(o.tenant_id,'recruiter',m.user_account_id)
      AND security.has_tenant_role(o.tenant_id,'tenant_admin')
"""


CONSULTANTS = """
    FROM tenant.tenant_membership c
    WHERE c.tenant_id=security.current_tenant_id()
      AND security.has_tenant_role(c.tenant_id,'tenant_admin')
      AND c.user_account_id<>security.current_user_id()
      AND security.is_tenant_member(c.tenant_id,c.user_account_id)
      AND security.has_tenant_role(c.tenant_id,'consultant',c.user_account_id)
"""


@router.get("/employer/consultants")
def consultants(session: Session = STAFF_SESSION):
    return rows(session, "SELECT c.id,right(c.user_account_id::text,12) AS reference "
                + CONSULTANTS + " ORDER BY c.id", {})


ScreeningText = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500,
                                               pattern=r"^[^\x00]+$")]


class ScreeningQuestion(Input):
    prompt: ScreeningText
    type: Literal["text", "boolean", "single_choice", "multiple_choice"]
    required: bool = Field(strict=True)
    options: list[ScreeningText] = Field(default_factory=list, max_length=20)

    @model_validator(mode="after")
    def check_choices(self):
        if self.type in ("text", "boolean"):
            if self.options:
                raise ValueError("Only choice questions have options")
        elif len(self.options) < 2 or len(set(o.casefold() for o in self.options)) != len(self.options):
            raise ValueError("Provide at least two distinct options")
        return self


class Vacancy(Input):
    questions: list[ScreeningQuestion] = Field(default_factory=list, max_length=20)
    consultant_membership_id: UUID | None = None
    posting_id: UUID
    membership_id: UUID
    title: str = Field(min_length=2, max_length=200)
    description: str = Field(min_length=10, max_length=5000)
    city: str = Field(min_length=1, max_length=120)
    positions: int = Field(gt=0, le=10000, strict=True)
    days: int = Field(gt=0, le=365, strict=True)
    category: Literal["permanent","general_staffing","professional_staffing","apprentice","campus_fresher","managed_remote"]
    employment: Literal["permanent","contract","internship","apprenticeship","temporary"]
    arrangement: Literal["onsite","remote","hybrid"]

    @model_validator(mode="after")
    def distinct_prompts(self):
        if len({q.prompt.casefold() for q in self.questions}) != len(self.questions):
            raise ValueError("Each question needs a distinct prompt")
        return self


@router.get("/employer/team")
def team(session: Session = STAFF_SESSION):
    return rows(session, """SELECT m.id AS membership_id,o.display_name,
        right(m.user_account_id::text,12) AS recruiter_reference""" + TEAM +
        " ORDER BY o.display_name,m.id", {})


@router.post("/employer/jobs", status_code=201)
def publish(body: Vacancy, session: Session = STAFF_SESSION):
    params = body.model_dump(exclude={"questions"})
    if body.questions and not session.execute(text("""
        SELECT to_regprocedure('recruitment.attach_screening_form(uuid,jsonb)') IS NOT NULL
    """)).scalar_one():
        raise AppError(503, "screening_unavailable", "Screening publication requires V028")
    params["reference"] = "JOB-" + body.posting_id.hex
    params["consulting"] = body.consultant_membership_id is not None
    job = required(session.execute(text("""
        INSERT INTO recruitment.job_requirement(
            id,tenant_id,organisation_id,public_id,title,description,job_category_key,
            employment_type_key,work_arrangement_key,job_status_key,city_name,
            positions_available,published_at,application_deadline,created_by,open_to_consultants)
        SELECT :posting_id,o.tenant_id,o.id,:reference,:title,:description,
            'job_category.' || :category,'employment_type.' || :employment,
            'work_arrangement.' || :arrangement,'job_status.published',:city,
            :positions,now(),now()+make_interval(days => :days),security.current_user_id(),:consulting
        """ + TEAM + """
        AND m.id=:membership_id ON CONFLICT DO NOTHING RETURNING id,public_id,application_deadline
    """), params), "Posting already exists or the team is no longer eligible.", 409)
    required(session.execute(text("""
        INSERT INTO recruitment.job_team_member
            (tenant_id,job_requirement_id,user_account_id,member_role_key,assigned_by)
        SELECT o.tenant_id,:posting_id,m.user_account_id,'job_member_role.recruiter',security.current_user_id()
    """ + TEAM + """
        AND m.id=:membership_id AND o.id=(SELECT organisation_id FROM recruitment.job_requirement
            WHERE id=:posting_id AND tenant_id=security.current_tenant_id())
        RETURNING id
    """),params), "Recruiter assignment changed. No job published.", 409)
    if body.questions:
        saved = session.execute(text("""
            SELECT recruitment.attach_screening_form(:job,CAST(:questions AS jsonb))
        """), {"job": job["id"], "questions": json.dumps([q.model_dump() for q in body.questions])}).scalar_one()
        if saved != len(body.questions):
            raise AppError(409, "screening_conflict", "Could not attach the screening form. No job published.")
        job["question_count"] = saved
    if body.consultant_membership_id:
        request = required(session.execute(text("""
            INSERT INTO sourcing.sourcing_request(tenant_id,job_requirement_id,requester_user_id,
                brief,target_count,due_at)
            SELECT tenant_id,id,security.current_user_id(),title,positions_available,application_deadline
            FROM recruitment.job_requirement
            WHERE id=:posting_id AND tenant_id=security.current_tenant_id() AND open_to_consultants
            RETURNING id
        """), params), "Sourcing request unavailable", 409)
        engagement = required(session.execute(text("""
            INSERT INTO sourcing.consultant_engagement(tenant_id,sourcing_request_id,consultant_user_id)
            SELECT c.tenant_id,:request_id,c.user_account_id
        """ + CONSULTANTS + " AND c.id=:consultant_membership_id RETURNING id"),
            {**params, "request_id": request["id"]}), "Consultant unavailable. No job published.", 409)
        audit(session, "consultant.invited", "consultant_engagement", engagement["id"])
        job["invited"] = True
    audit(session, "job.published", "job_requirement", job["id"])
    audit(session, "job.recruiter_assigned", "job_requirement", job["id"])
    return job


@router.get("/employer/activity")
def activity(session: Session = STAFF_SESSION):
    return rows(session, """
        SELECT occurred_at,action_code,resource_type,resource_id
        FROM security.audit_event WHERE tenant_id=security.current_tenant_id()
          AND (security.has_tenant_role(tenant_id,'tenant_admin')
               OR security.has_tenant_role(tenant_id,'employer_admin'))
          AND resource_type IN ('job_requirement','application')
        ORDER BY occurred_at DESC,id DESC LIMIT 25
    """, {})
