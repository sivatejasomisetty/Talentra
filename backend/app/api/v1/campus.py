"""University reporting and student-controlled placement sharing."""
from typing import Literal
from uuid import UUID

from fastapi import APIRouter
from pydantic import AwareDatetime
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.api.v1.hiring import Input, rows
from app.auth.dependencies import CANDIDATE_SESSION, STAFF_SESSION
from app.core.exceptions import AppError, AuthorizationError

router = APIRouter(prefix="/campus", tags=["campus"])


@router.get("/overview")
def overview(session: Session = STAFF_SESSION):
    campus = session.execute(text("""
        SELECT id AS tenant_id, tenant_name, now() AS snapshot_at
        FROM tenant.tenant
        WHERE id=security.current_tenant_id() AND security.is_tenant_member(id)
          AND tenant_type_key='tenant_type.university'
          AND tenant_status_key='tenant_status.active' AND deleted_at IS NULL
          AND (security.has_tenant_role(id,'placement_officer')
               OR security.has_tenant_role(id,'tenant_admin'))
    """)).mappings().one_or_none()
    if not campus:
        raise AuthorizationError("Active university placement role required")

    # Start from this campus's grants. Each application has at most one
    # non-revoked grant per purpose and tenant. No employer job join is needed.
    applications = session.execute(text("""
        WITH shared AS (
            SELECT a.candidate_profile_id, a.tenant_id AS employer,
                   split_part(a.application_status_key,'.',2) AS stage
            FROM recruitment.application_visibility_grant v
            JOIN recruitment.application a ON a.id=v.application_id
            JOIN profile.candidate_tenant_affiliation f
              ON f.tenant_id=v.tenant_id AND f.candidate_profile_id=a.candidate_profile_id
            JOIN profile.candidate_access_grant g
              ON g.tenant_id=v.tenant_id AND g.candidate_profile_id=a.candidate_profile_id
            WHERE v.tenant_id=security.current_tenant_id() AND a.tenant_id<>v.tenant_id
              AND v.purpose_key='grant_purpose.placement_support' AND g.purpose_key=v.purpose_key
              AND v.revoked_at IS NULL AND v.granted_at<=now()
              AND (v.expires_at IS NULL OR v.expires_at>now())
              AND g.revoked_at IS NULL AND g.granted_at<=now()
              AND (g.expires_at IS NULL OR g.expires_at>now())
              AND f.affiliation_type_key='affiliation_type.student'
              AND f.affiliation_status_key='affiliation_status.active'
              AND (f.start_date IS NULL OR f.start_date<=current_date)
              AND (f.end_date IS NULL OR f.end_date>=current_date)
              AND NOT security.is_blocked_from_candidate(a.candidate_profile_id)
        )
        SELECT count(*) AS applications, count(DISTINCT candidate_profile_id) AS students,
               count(DISTINCT employer) AS employers,
               count(DISTINCT candidate_profile_id) FILTER (WHERE stage='joined') AS joined_students,
               (SELECT coalesce(jsonb_object_agg(stage,n),'{}'::jsonb)
                FROM (SELECT stage,count(*) n FROM shared GROUP BY stage) s) AS stages
        FROM shared
    """)).mappings().one()
    drives = rows(session, """
        SELECT d.id,d.title,d.drive_code,d.drive_status,d.registration_start,d.registration_end,
               d.drive_date,d.min_cgpa,d.max_active_backlogs,
               count(e.id) AS assessed,
               count(*) FILTER (WHERE e.eligibility_status='eligible') AS eligible,
               count(*) FILTER (WHERE e.eligibility_status='ineligible') AS ineligible,
               count(*) FILTER (WHERE e.eligibility_status='opted_in') AS opted_in,
               count(*) FILTER (WHERE e.eligibility_status='opted_out') AS opted_out,
               count(*) FILTER (WHERE e.eligibility_status='placed') AS placed
        FROM campus.placement_drive d
        LEFT JOIN (
            campus.placement_eligibility e
            JOIN profile.candidate_tenant_affiliation f
              ON f.id=e.candidate_tenant_affiliation_id AND f.affiliation_type_key='affiliation_type.student'
             AND (f.start_date IS NULL OR f.start_date<=current_date)
            JOIN profile.candidate_access_grant g
              ON g.id=e.candidate_access_grant_id AND g.granted_at<=now()
        ) ON e.placement_drive_id=d.id AND e.tenant_id=d.tenant_id
        WHERE d.tenant_id=security.current_tenant_id()
        GROUP BY d.id ORDER BY d.drive_date DESC NULLS LAST,d.id
    """, {})
    return {**campus, **applications, "drives": drives}


def sharing_available(session):
    if not session.execute(text("SELECT to_regprocedure('campus.student_permissions()') IS NOT NULL")).scalar_one():
        raise AppError(503, "unavailable", "Placement sharing requires V027")


@router.get("/me")
def permissions(session: Session = STAFF_SESSION):
    sharing_available(session)
    return rows(session, "SELECT * FROM campus.student_permissions() ORDER BY university_name,university_id", {})


class Consent(Input):
    grant_id: UUID | None
    granted_at: AwareDatetime | None


class Share(Consent):
    days: Literal[7, 30, 90]


class Revoke(Input):
    granted_at: AwareDatetime


def change(session, statement, values):
    sharing_available(session)
    result = session.execute(text(statement), values).scalar_one()
    if result is None:
        raise AppError(409, "conflict", "Check your current placement permissions and try again")
    return result


@router.post("/share/{application_id}")
def share(application_id: UUID, body: Share, session: Session = CANDIDATE_SESSION):
    expires = change(session, """
        SELECT campus.share_application(:application,:days,:grant_id,:granted_at)
    """, {"application": application_id, **body.model_dump()})
    return {"expires_at": expires}


@router.post("/revoke/{grant_id}")
def revoke(grant_id: UUID, body: Revoke, session: Session = CANDIDATE_SESSION):
    count = change(session, """
        SELECT campus.revoke_placement_access(:grant_id,:granted_at)
    """, {"grant_id": grant_id, **body.model_dump()})
    return {"applications_revoked": count}
