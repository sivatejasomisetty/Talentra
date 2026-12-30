"""Gig and sourcing actions. All scope is derived from the verified request context."""
from decimal import Decimal
from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Query
from pydantic import AwareDatetime, Field, model_validator
from sqlalchemy import text
from sqlalchemy.exc import DBAPIError
from sqlalchemy.orm import Session

from app.auth.dependencies import STAFF_SESSION, WORKER_SESSION
from app.core.exceptions import AppError, AuthorizationError
from .hiring import Input, Submission, audit, required, rows

router = APIRouter(tags=["marketplace"])
PAGE = " LIMIT 25 OFFSET :offset"
ADMIN = """(security.has_tenant_role(security.current_tenant_id(),'tenant_admin')
         OR security.has_tenant_role(security.current_tenant_id(),'employer_admin'))"""
ORG = """
    FROM organisation.organisation o
    WHERE o.tenant_id=security.current_tenant_id() AND o.deleted_at IS NULL
      AND o.verification_status_key='verification_status.verified'
      AND o.organisation_type_key='organisation_type.employer' AND """ + ADMIN
OPEN = """
    FROM gig.gig_request r
    JOIN gig.gig_worker_profile w ON w.user_account_id=security.current_user_id()
      AND w.worker_status_key='gig_worker_status.active'
    WHERE r.tenant_id=security.current_tenant_id()
      AND r.request_status_key='gig_request_status.open' AND r.start_at>now()
      AND r.accepted_count<r.capacity AND r.created_by IS DISTINCT FROM w.user_account_id
      AND NOT EXISTS (SELECT FROM gig.gig_application a
          WHERE a.gig_request_id=r.id AND a.gig_worker_profile_id=w.id)
"""
# Cross-workspace conflicts involve only the actor's assignments. Never return their details.
OVERLAP = """EXISTS (SELECT FROM gig.gig_assignment g
    WHERE g.gig_worker_profile_id=w.id
      AND g.assignment_status_key IN ('gig_assignment_status.assigned','gig_assignment_status.in_progress')
      AND tstzrange(g.start_at,g.end_at,'[)') && tstzrange(r.start_at,r.end_at,'[)'))"""
FIELDS = """r.id,r.public_id,r.title,r.description,r.start_at,r.end_at,r.capacity,
    r.accepted_count,r.price_amount::text AS price,r.currency_code,
    split_part(r.pricing_type_key,'.',2) AS basis,split_part(r.service_category_key,'.',2) AS category"""


@router.get("/gigs")
def openings(offset: int = Query(0, ge=0), session: Session = WORKER_SESSION):
    return rows(session, "SELECT " + FIELDS + ", " + OVERLAP + " AS overlaps " + OPEN
                + " ORDER BY r.start_at,r.id" + PAGE, {"offset": offset})


@router.post("/gigs/{gig_id}/applications", status_code=201)
def apply(gig_id: UUID, body: Submission, session: Session = WORKER_SESSION):
    row = required(session.execute(text("""
        INSERT INTO gig.gig_application(tenant_id,gig_request_id,gig_worker_profile_id,cover_note)
        SELECT r.tenant_id,r.id,w.id,nullif(:note,'')
    """ + OPEN + " AND r.id=:id AND NOT " + OVERLAP + " ON CONFLICT DO NOTHING RETURNING id"),
        {"id": gig_id, "note": body.cover_note}), "Check availability or previous applications", 409)
    audit(session, "gig.application.submitted", "gig_application", row["id"])
    return row


def has_decisions(session):
    return session.execute(text(
        "SELECT to_regprocedure('gig.decide_application(uuid,text,uuid)') IS NOT NULL"
    )).scalar_one() is True


@router.get("/gigs/mine")
def mine(offset: int = Query(0, ge=0), session: Session = WORKER_SESSION):
    # On earlier schemas a filled request can disappear under RLS.
    shift = has_decisions(session)
    action = "r.worker_action" if shift else "NULL::text AS worker_action"
    request = ("LEFT JOIN LATERAL gig.worker_shift(a.id) r ON true" if shift else
               "LEFT JOIN gig.gig_request r ON (r.id,r.tenant_id)=(a.gig_request_id,a.tenant_id)")
    return rows(session, f"""
        SELECT a.id,r.title,a.applied_at,split_part(a.application_status_key,'.',2) AS status,
            split_part(g.assignment_status_key,'.',2) AS assignment,{action},
            coalesce(g.start_at,r.start_at) AS start_at,coalesce(g.end_at,r.end_at) AS end_at,
            f.external_status,f.currency_code,f.total_earnings::text AS total_earnings,
            f.estimated_earnings::text AS estimated_earnings,f.projected_earnings::text AS projected_earnings,
            f.last_reconciled_at
        FROM gig.gig_application a
        JOIN gig.gig_worker_profile w ON w.id=a.gig_worker_profile_id
        {request}
        LEFT JOIN gig.gig_assignment g ON (g.gig_application_id,g.tenant_id)=(a.id,a.tenant_id)
            AND g.gig_worker_profile_id=w.id
        LEFT JOIN gig.external_fulfilment_reference f ON f.gig_assignment_id=g.id
        WHERE a.tenant_id=security.current_tenant_id() AND w.user_account_id=security.current_user_id()
        ORDER BY a.applied_at DESC,a.id
    """ + PAGE, {"offset": offset})


# V004 guarantees at most one assignment per application. A cancellation
# releases capacity but preserves the original acceptance.
OUTCOMES = """
    SELECT now() AS as_of, CAST(:days AS integer) AS days,
        count(*) AS applications,
        count(*) FILTER (WHERE g.id IS NOT NULL) AS accepted,
        count(*) FILTER (WHERE g.assignment_status_key='gig_assignment_status.cancelled') AS cancelled,
        count(*) FILTER (WHERE a.application_status_key='gig_application_status.applied') AS pending,
        count(*) FILTER (WHERE a.application_status_key='gig_application_status.withdrawn') AS withdrawn,
        count(*) FILTER (WHERE a.application_status_key='gig_application_status.rejected') AS rejected,
        count(*) FILTER (WHERE (a.application_status_key='gig_application_status.accepted')
            IS DISTINCT FROM (g.id IS NOT NULL)
            OR g.gig_worker_profile_id<>a.gig_worker_profile_id OR g.gig_request_id<>a.gig_request_id
            OR g.created_at<a.applied_at OR g.created_at>now()) AS conflicts
    FROM gig.gig_application a
    LEFT JOIN gig.gig_assignment g ON (g.gig_application_id,g.tenant_id)=(a.id,a.tenant_id)
    WHERE a.tenant_id=security.current_tenant_id()
      AND a.applied_at BETWEEN now()-CAST(:days AS integer)*interval '24 hours' AND now()
"""
PERSONAL = """
    AND EXISTS (SELECT FROM gig.gig_worker_profile w WHERE w.id=a.gig_worker_profile_id
        AND w.user_account_id=security.current_user_id() AND w.worker_status_key='gig_worker_status.active')
"""


# Cancellation history does not reconstruct every earlier roster. Measure
# the last booking on the retained roster only when all places are occupied.
FILL_TIMES = """
    CROSS JOIN (
      SELECT coalesce(jsonb_object_agg(kind, to_jsonb(stats)-'kind'), '{}'::jsonb) AS fill_times
      FROM (
        SELECT CASE WHEN capacity=1 THEN 'single' ELSE 'multiple' END AS kind,
          count(*) AS requests, count(first_hours) AS started,
          count(*) FILTER (WHERE retained=capacity) AS filled,
          count(*) FILTER (WHERE retained<>accepted_count OR invalid_time) AS conflicts,
          percentile_cont(0.5) WITHIN GROUP (ORDER BY first_hours) AS first_hours,
          percentile_cont(0.5) WITHIN GROUP (ORDER BY roster_hours)
            FILTER (WHERE retained=capacity) AS full_hours
        FROM (
          SELECT r.id,r.capacity,r.accepted_count,
            count(g.id) FILTER (WHERE g.assignment_status_key<>'gig_assignment_status.cancelled') AS retained,
            bool_or(g.created_at<r.created_at OR g.created_at>now()) AS invalid_time,
            extract(epoch FROM min(g.created_at)-r.created_at)/3600 AS first_hours,
            extract(epoch FROM (max(g.created_at) FILTER (
              WHERE g.assignment_status_key<>'gig_assignment_status.cancelled'))-r.created_at)/3600 AS roster_hours
          FROM gig.gig_request r
          LEFT JOIN gig.gig_assignment g ON (g.tenant_id,g.gig_request_id)=(r.tenant_id,r.id)
          WHERE r.tenant_id=security.current_tenant_id()
            AND r.request_status_key<>'gig_request_status.cancelled'
            AND r.created_at BETWEEN now()-CAST(:days AS integer)*interval '24 hours' AND now()
          GROUP BY r.id,r.capacity,r.accepted_count,r.created_at
        ) roster GROUP BY 1
      ) stats
    ) staffing
"""


def outcomes_sql(*, personal: bool) -> str:
    # Keep the submission and scheduled-end cohorts independent, at one cutoff.
    scope = PERSONAL if personal else ""
    workforce = "" if personal else """
        ,count(*) FILTER (WHERE done>0) AS workers
        ,count(*) FILTER (WHERE done>=2) AS repeat_workers
    """
    return f"""
        SELECT submissions.*, shifts.* {"" if personal else ", staffing.fill_times"}
        FROM ({OUTCOMES} {scope}) submissions
        CROSS JOIN (
          SELECT coalesce(sum(n),0)::bigint AS due,
            coalesce(sum(done),0)::bigint AS completed,
            coalesce(sum(stopped),0)::bigint AS due_cancelled,
            coalesce(sum(open_count),0)::bigint AS overdue,
            coalesce(sum(matched),0)::bigint AS provider_completed
            {workforce}
          FROM (
            SELECT a.gig_worker_profile_id, count(*) AS n,
              count(*) FILTER (WHERE a.assignment_status_key='gig_assignment_status.completed') AS done,
              count(*) FILTER (WHERE a.assignment_status_key='gig_assignment_status.cancelled') AS stopped,
              count(*) FILTER (WHERE a.assignment_status_key IN
                ('gig_assignment_status.assigned','gig_assignment_status.in_progress')) AS open_count,
              count(*) FILTER (WHERE a.assignment_status_key='gig_assignment_status.completed'
                AND f.external_status='completed' AND f.last_reconciled_at BETWEEN a.start_at AND now()) AS matched
            FROM gig.gig_assignment a
            LEFT JOIN gig.external_fulfilment_reference f ON f.gig_assignment_id=a.id
            WHERE a.tenant_id=security.current_tenant_id()
              AND a.end_at BETWEEN now()-CAST(:days AS integer)*interval '24 hours' AND now()
              {scope}
            GROUP BY a.gig_worker_profile_id
          ) per_worker
        ) shifts
        {"" if personal else FILL_TIMES}
    """


@router.get("/gigs/outcomes")
def worker_outcomes(days: int = Query(90, ge=1, le=365), session: Session = WORKER_SESSION):
    return rows(session, outcomes_sql(personal=True), {"days": days})


@router.get("/employer/gigs/outcomes")
def employer_outcomes(days: int = Query(90, ge=1, le=365), session: Session = STAFF_SESSION):
    if not session.execute(text("SELECT " + ADMIN)).scalar_one():
        raise AuthorizationError("Gig administration required")
    return rows(session, outcomes_sql(personal=False), {"days": days})


@router.get("/gigs/earnings")
def earnings(session: Session = WORKER_SESSION):
    # One reference per assignment. A missing value stays NULL and contributes
    # no observation. Preserve decimal precision through the browser boundary.
    return rows(session, """
        SELECT f.currency_code,count(*) AS snapshots,
            max(f.last_reconciled_at) AS latest,
            sum(f.total_earnings)::text AS total,count(f.total_earnings) AS total_count,
            sum(f.estimated_earnings)::text AS estimated,count(f.estimated_earnings) AS estimated_count,
            sum(f.projected_earnings)::text AS projected,count(f.projected_earnings) AS projected_count
        FROM gig.gig_assignment g
        JOIN gig.gig_worker_profile w ON w.id=g.gig_worker_profile_id
        JOIN gig.external_fulfilment_reference f ON f.gig_assignment_id=g.id
        WHERE g.tenant_id=security.current_tenant_id() AND w.user_account_id=security.current_user_id()
          AND w.worker_status_key='gig_worker_status.active'
          AND f.currency_code IS NOT NULL AND f.last_reconciled_at IS NOT NULL
        GROUP BY f.currency_code ORDER BY f.currency_code
    """, {})


class Gig(Input):
    posting_id: UUID
    organisation_id: UUID
    title: str = Field(min_length=2, max_length=200)
    description: str = Field(min_length=10, max_length=5000)
    category: Literal["software", "design", "operations", "field_work", "other"]
    start_at: AwareDatetime
    end_at: AwareDatetime
    capacity: int = Field(gt=0, le=2147483647, strict=True)
    basis: Literal["fixed", "daily", "hourly"]
    amount: Decimal = Field(gt=0, max_digits=14, decimal_places=2)
    currency: Literal["INR", "USD", "GBP", "SGD", "CAD", "AUD"]

    @model_validator(mode="after")
    def ordered(self):
        if self.end_at <= self.start_at:
            raise ValueError("End must follow start")
        return self


@router.get("/employer/gigs")
def requests(offset: int = Query(0, ge=0), session: Session = STAFF_SESSION):
    if not session.execute(text("SELECT " + ADMIN)).scalar_one():
        raise AuthorizationError("Gig administration required")
    return {
        "organisations": rows(session, "SELECT o.id,o.display_name " + ORG + " ORDER BY o.display_name,o.id", {}),
        "capacity": required(session.execute(text("""
            SELECT count(*) AS shifts,coalesce(sum(capacity),0) AS places,
                   coalesce(sum(accepted_count),0) AS reserved
            FROM gig.gig_request WHERE tenant_id=security.current_tenant_id()
              AND request_status_key IN ('gig_request_status.open','gig_request_status.filled')
              AND start_at>now()
        """))),
        "requests": rows(session, "SELECT " + FIELDS + """,
            (CAST(:decision AS boolean) AND r.start_at>now()
             AND r.request_status_key='gig_request_status.filled') AS review_filled,
            split_part(r.request_status_key,'.',2) AS status,
            (SELECT count(*) FROM gig.gig_application a WHERE a.gig_request_id=r.id
              AND a.application_status_key='gig_application_status.applied') AS pending,
            (r.start_at>now() AND r.request_status_key='gig_request_status.open'
             AND r.accepted_count<r.capacity) AS available
            FROM gig.gig_request r WHERE r.tenant_id=security.current_tenant_id()
            ORDER BY r.created_at DESC,r.id
        """ + PAGE, {"offset": offset, "decision": has_decisions(session)}),
    }


@router.post("/employer/gigs", status_code=201)
def publish(body: Gig, session: Session = STAFF_SESSION):
    row = required(session.execute(text("""
        INSERT INTO gig.gig_request(tenant_id,requester_organisation_id,public_id,title,description,
          service_category_key,start_at,end_at,capacity,pricing_type_key,price_amount,currency_code,
          external_fulfilment_required,created_by)
        SELECT o.tenant_id,o.id,:reference,:title,:description,'gig_service_category.' || :category,
          :start_at,:end_at,:capacity,'gig_pricing_type.' || :basis,:amount,:currency,true,security.current_user_id()
    """ + ORG + """
        AND o.id=:organisation_id AND :start_at>now()
        ON CONFLICT DO NOTHING RETURNING id,public_id
    """), {**body.model_dump(exclude={"posting_id"}), "reference": "GIG-" + body.posting_id.hex}),
        "Check organisation, start time or duplicate publication", 409)
    audit(session, "gig.request.published", "gig_request", row["id"])
    return row


VACANCY = "(r.request_status_key='gig_request_status.open' AND r.accepted_count<r.capacity)"
PENDING = """
    FROM gig.gig_application a
    JOIN gig.gig_request r ON (r.id,r.tenant_id)=(a.gig_request_id,a.tenant_id)
    JOIN gig.gig_worker_profile w ON w.id=a.gig_worker_profile_id
    WHERE a.tenant_id=security.current_tenant_id() AND r.id=:gig
      AND a.application_status_key='gig_application_status.applied'
      AND r.start_at>now() AND w.worker_status_key='gig_worker_status.active'
      AND w.user_account_id<>security.current_user_id()
      AND NOT EXISTS (SELECT FROM gig.worker_list_entry l WHERE l.tenant_id=r.tenant_id
          AND l.organisation_id=r.requester_organisation_id AND l.gig_worker_profile_id=w.id
          AND l.list_type_key='gig_worker_list_type.blacklist') AND """ + ADMIN


@router.get("/employer/gigs/{gig_id}/applications")
def applicants(gig_id: UUID, offset: int = Query(0, ge=0), session: Session = STAFF_SESSION):
    return rows(session, "SELECT a.id,w.public_name,a.cover_note,a.applied_at,"
                "CAST(:decision AS boolean) AS can_reject," + VACANCY + " AS can_accept " + PENDING
                + " AND (" + VACANCY + " OR (CAST(:decision AS boolean) AND r.request_status_key='gig_request_status.filled'))"
                + " ORDER BY a.applied_at,a.id" + PAGE,
                {"gig": gig_id, "offset": offset, "decision": has_decisions(session)})


def transition(session, sql, params):
    try:
        return required(session.execute(text(sql), params), "Action no longer available", 409)
    except DBAPIError as exc:
        if getattr(exc.orig, "sqlstate", None) in {"P0001", "P0002", "23P01", "23505"}:
            raise AppError(409, "conflict", "Status, capacity or schedule changed") from exc
        raise


@router.post("/employer/gigs/{gig_id}/applications/{application_id}/accept")
def accept(gig_id: UUID, application_id: UUID, session: Session = STAFF_SESSION):
    return transition(session, "SELECT gig.accept_gig_application(a.id,security.current_user_id()) AS assignment_id "
                      + PENDING + " AND " + VACANCY + " AND a.id=:id", {"gig": gig_id, "id": application_id})


def decide_application(session, application, action, request=None):
    if not has_decisions(session):
        raise AppError(503, "decisions_unavailable", "Gig decisions require V029")
    result = session.execute(text("""
        SELECT gig.decide_application(:application,:action,:request)
    """), {"application": application, "action": action, "request": request}).scalar_one()
    if result is None:
        raise AppError(409, "conflict", "Gig action unavailable. Refresh before retrying.")
    return {"status": result}


@router.post("/employer/gigs/{gig_id}/applications/{application_id}/reject")
def reject(gig_id: UUID, application_id: UUID, session: Session = STAFF_SESSION, body: Input | None = None):
    return decide_application(session, application_id, "reject", gig_id)


@router.post("/gigs/applications/{application_id}/withdraw")
def withdraw(application_id: UUID, session: Session = WORKER_SESSION, body: Input | None = None):
    return decide_application(session, application_id, "withdraw")


@router.post("/gigs/applications/{application_id}/cancel")
def cancel(application_id: UUID, session: Session = WORKER_SESSION, body: Input | None = None):
    return decide_application(session, application_id, "cancel")


BRIEFS = """
    FROM sourcing.consultant_engagement e
    JOIN sourcing.sourcing_request s ON (s.id,s.tenant_id)=(e.sourcing_request_id,e.tenant_id)
    WHERE e.tenant_id=security.current_tenant_id() AND e.consultant_user_id=security.current_user_id()
      AND security.has_tenant_role(e.tenant_id,'consultant')
"""
ACTIVE = "(s.request_status_key='sourcing_request_status.open' AND (s.due_at IS NULL OR s.due_at>now()))"


@router.get("/consulting")
def briefs(offset: int = Query(0, ge=0), session: Session = STAFF_SESSION):
    return rows(session, """
        SELECT e.id,s.brief,s.target_count,s.due_at,split_part(e.engagement_status_key,'.',2) AS status,
          CASE WHEN e.engagement_status_key='engagement_status.accepted' THEN
            (SELECT j.title FROM recruitment.job_requirement j
              WHERE j.tenant_id=s.tenant_id AND j.id=s.job_requirement_id AND j.deleted_at IS NULL
                AND j.open_to_consultants AND j.job_status_key='job_status.published') END AS job,
    """ + ACTIVE + " AS active " + BRIEFS + " ORDER BY s.created_at DESC,e.id" + PAGE, {"offset": offset})


class Response(Input):
    accept: bool = Field(strict=True)


@router.post("/consulting/{engagement_id}/respond")
def respond(engagement_id: UUID, body: Response, session: Session = STAFF_SESSION):
    result = transition(session, "SELECT e.id,sourcing.respond_to_engagement(e.id,:accept) AS response "
                      + BRIEFS + " AND e.id=:id AND e.engagement_status_key='engagement_status.invited'"
                      + " AND (NOT :accept OR " + ACTIVE + ")", {"id": engagement_id, "accept": body.accept})

    # Only now does the consultant have job visibility. Roll back the response
    # and its audit event if the job was withdrawn before the invitation was opened.
    if body.accept:
        required(session.execute(text("""
            SELECT e.id FROM sourcing.consultant_engagement e
            JOIN sourcing.sourcing_request s ON (s.id,s.tenant_id)=(e.sourcing_request_id,e.tenant_id)
            JOIN recruitment.job_requirement j ON (j.id,j.tenant_id)=(s.job_requirement_id,s.tenant_id)
            WHERE e.id=:id AND e.tenant_id=security.current_tenant_id()
              AND e.consultant_user_id=security.current_user_id()
              AND e.engagement_status_key='engagement_status.accepted'
              AND j.open_to_consultants AND j.job_status_key='job_status.published'
              AND j.deleted_at IS NULL AND j.published_at<=now()
              AND (j.application_deadline IS NULL OR j.application_deadline>=now())
        """), {"id": engagement_id}), "Job is no longer available", 409)
    return {"id": result["id"]}
