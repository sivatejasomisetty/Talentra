"""Narrow workspace operations. Identity is always resolved by the session dependency."""
from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.auth.dependencies import get_candidate_session, get_db_session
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


def required(result, message="Record unavailable", code=404):
    row = result.mappings().one_or_none()
    if row is None:
        raise AppError(code, "conflict" if code == 409 else "not_found", message)
    return dict(row)


def rows(session, sql, params):
    return [dict(r) for r in session.execute(text(sql), params).mappings().all()]


@router.get("/tenants")
def selected_workspace(session: Session = Depends(get_db_session)):
    # RLS only permits the verified current membership.
    return rows(session, """
        SELECT id,tenant_name FROM tenant.tenant
        WHERE id=security.current_tenant_id() AND deleted_at IS NULL
          AND tenant_status_key='tenant_status.active' AND security.is_tenant_member(id)
    """, {})


@router.get("/candidates/me")
def profile(session: Session = Depends(get_db_session)):
    return required(session.execute(text("""
        SELECT full_name,headline,summary,updated_at FROM profile.candidate_profile
        WHERE user_account_id=security.current_user_id() AND deleted_at IS NULL
    """)))


@router.patch("/candidates/me")
def edit_profile(body: Profile, session: Session = Depends(get_db_session)):
    return required(session.execute(text("""
        UPDATE profile.candidate_profile SET full_name=:full_name,
          headline=nullif(:headline,''),summary=nullif(:summary,''),
          updated_at=clock_timestamp(), updated_by=security.current_user_id()
        WHERE user_account_id=security.current_user_id() AND deleted_at IS NULL
        RETURNING full_name,headline,summary,updated_at
    """), body.model_dump()))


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
    WHERE q.job_requirement_id=j.id AND q.is_required)"""
JOB = f"""SELECT j.id,j.title,j.city_name,j.employment_type_key,j.application_deadline,
    j.positions_available, {QUESTIONNAIRE} AS questionnaire,
    EXISTS(SELECT FROM recruitment.application a WHERE a.job_requirement_id=j.id
        AND a.candidate_profile_id=p.id) AS applied"""


@router.get("/jobs")
def jobs(q: str = Query("", max_length=100), offset: int = Query(0, ge=0),
         session: Session = Depends(get_candidate_session)):
    return rows(session, JOB + OPEN_JOB + """
        AND strpos(lower(concat_ws(' ',j.title,j.city_name)),lower(:query))>0
        ORDER BY j.published_at DESC,j.id LIMIT 25 OFFSET :offset
    """, {"query": q.strip(), "offset": offset})


@router.get("/jobs/{job_id}")
def detail(job_id: UUID, session: Session = Depends(get_candidate_session)):
    return required(session.execute(text(JOB + ",j.description " + OPEN_JOB + " AND j.id=:job"),
                                    {"job": job_id}))


@router.post("/jobs/{job_id}/applications", status_code=201)
def apply(job_id: UUID, body: Submission, session: Session = Depends(get_candidate_session)):
    # A concurrent submission is resolved by the unique application constraints.
    # Do not silently bypass required screening or invent a reapplication cooldown.
    return required(session.execute(text("""
        INSERT INTO recruitment.application
          (tenant_id,job_requirement_id,candidate_profile_id,cover_note,created_by,updated_by)
        SELECT j.tenant_id,j.id,p.id,nullif(:note,''),security.current_user_id(),security.current_user_id()
    """ + OPEN_JOB + " AND j.id=:job AND NOT " + QUESTIONNAIRE + """
        ON CONFLICT DO NOTHING RETURNING id,submitted_at,row_version
    """), {"job": job_id, "note": body.cover_note}),
        "Job unavailable, questionnaire required or already applied. Refresh your applications.", 409)


@router.get("/applications/me")
def my_applications(offset: int = Query(0, ge=0), session: Session = Depends(get_candidate_session)):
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
def withdraw(application_id: UUID, body: Version, session: Session = Depends(get_candidate_session)):
    return required(session.execute(text("""
        UPDATE recruitment.application a SET application_status_key='application_status.withdrawn',
            row_version=a.row_version+1,updated_at=now(),updated_by=security.current_user_id()
        WHERE a.id=:id AND a.tenant_id=security.current_tenant_id() AND a.row_version=:version
          AND security.owns_candidate_profile(a.candidate_profile_id)
          AND a.application_status_key IN ('application_status.applied','application_status.screening',
            'application_status.shortlisted','application_status.interview','application_status.offered')
        RETURNING id,row_version
    """), {"id": application_id, "version": body.row_version}), "Application changed or unavailable.", 409)


ASSIGNED = """
    j.tenant_id=security.current_tenant_id() AND j.deleted_at IS NULL
    AND security.has_tenant_role(j.tenant_id,'recruiter')
    AND security.is_assigned_job_member(j.id,j.tenant_id)
"""
VISIBLE = """
    security.has_candidate_grant(a.candidate_profile_id,a.tenant_id,'grant_purpose.job_application')
    AND NOT security.is_blocked_from_candidate(a.candidate_profile_id)
    AND security.can_access_candidate_profile(a.candidate_profile_id)
"""


@router.get("/recruiter/jobs")
def assigned_jobs(offset: int = Query(0, ge=0), session: Session = Depends(get_db_session)):
    return rows(session, """
        SELECT j.id,j.title,j.city_name,j.positions_available,
            split_part(j.job_status_key,'.',2) AS stage
        FROM recruitment.job_requirement j WHERE """ + ASSIGNED + """
        ORDER BY j.created_at DESC,j.id LIMIT 25 OFFSET :offset
    """, {"offset": offset})


@router.get("/recruiter/jobs/{job_id}/applications")
def queue(job_id: UUID, offset: int = Query(0, ge=0), session: Session = Depends(get_db_session)):
    return rows(session, """
        SELECT a.id,a.row_version,a.submitted_at,split_part(a.application_status_key,'.',2) AS stage,
               p.headline
        FROM recruitment.application a
        JOIN recruitment.job_requirement j ON (j.id,j.tenant_id)=(a.job_requirement_id,a.tenant_id)
        JOIN profile.candidate_profile p ON p.id=a.candidate_profile_id AND p.deleted_at IS NULL
        WHERE j.id=:job AND """ + ASSIGNED + " AND " + VISIBLE + """
        ORDER BY a.submitted_at DESC,a.id LIMIT 25 OFFSET :offset
    """, {"job": job_id, "offset": offset})


NEXT = {
    "applied": ("screening", "shortlisted", "rejected"),
    "screening": ("shortlisted", "interview", "rejected"),
    "shortlisted": ("interview", "rejected"),
    "interview": ("offered", "rejected"),
    "offered": ("joined", "rejected"),
}


@router.patch("/recruiter/jobs/{job_id}/applications/{application_id}")
def decide(job_id: UUID, application_id: UUID, body: Decision, session: Session = Depends(get_db_session)):
    params = {"job": job_id, "id": application_id, "version": body.row_version,
              "stage": "application_status." + body.stage,
              "previous": ["application_status." + k for k,v in NEXT.items() if body.stage in v]}
    if body.stage == "joined":
        # Serialize capacity decisions through this API before the count snapshot.
        required(session.execute(text("""
            SELECT pg_advisory_xact_lock(26002,hashtext(j.id::text)) AS locked
            FROM recruitment.job_requirement j WHERE j.id=:job AND """ + ASSIGNED), params))
    return required(session.execute(text("""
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
