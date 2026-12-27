from collections.abc import Mapping, Sequence
from datetime import datetime
from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.auth.dependencies import get_current_principal, get_db_session, get_requested_tenant_id
from app.core.exceptions import AuthorizationError
from app.auth.principal import Principal

router = APIRouter(prefix="/analytics", tags=["analytics"])


class ChartPoint(BaseModel):
    label: str
    value: int


class CategoryMonth(ChartPoint):
    month: str
    joined: int


class SourcePoint(ChartPoint):
    joined: int
    aged_applied: int
    recent: int
    recent_joined: int
    recent_aged_applied: int


class TopJob(BaseModel):
    title: str
    city: str
    status: str
    applications: int
    joined: int


class AnalyticsMetrics(BaseModel):
    registered_candidates: int
    total_jobs: int
    published_jobs: int
    applications: int
    unique_applicants: int
    unique_joined_applicants: int
    joined: int
    applications_last_30_days: int
    applications_per_job: float
    median_days_to_join: float | None


class AnalyticsDataQuality(BaseModel):
    applications_missing_status_history: int


class AnalyticsOverview(BaseModel):
    scope: Literal["tenant"]
    tenant_id: UUID
    snapshot_at: datetime
    metrics: AnalyticsMetrics
    applications_by_status: list[ChartPoint]
    applications_by_month: list[ChartPoint]
    applications_by_source: list[SourcePoint]
    registrations_by_month: list[ChartPoint]
    jobs_by_status: list[ChartPoint]
    jobs_by_employment_type: list[ChartPoint]
    jobs_by_city: list[ChartPoint]
    category_months: list[CategoryMonth]
    jobs_by_category: list[ChartPoint]
    top_skills_in_demand: list[ChartPoint]
    top_jobs_by_applications: list[TopJob]
    data_quality: AnalyticsDataQuality


def _chart_rows(rows: Sequence[Mapping[str, object]]) -> list[dict[str, str | int]]:
    return [{"label": str(row["label"]), "value": int(row["value"] or 0)} for row in rows]


def _analytics_scope(session: Session, principal: Principal, requested_tenant_id: UUID | None):
    tenant_id = requested_tenant_id or principal.tenant_id
    if tenant_id is None:
        raise AuthorizationError("A tenant workspace is required for analytics")

    role_check = session.execute(
        text(
            """
            SELECT
                security.has_tenant_role(:tenant_id, 'tenant_admin')
                OR security.has_tenant_role(:tenant_id, 'employer_admin')
                OR security.has_tenant_role(:tenant_id, 'recruiter')
                OR security.has_tenant_role(:tenant_id, 'placement_officer')
            """
        ),
        {"tenant_id": tenant_id},
    ).scalar_one()
    if not role_check:
        raise AuthorizationError("Your workspace role does not allow analytics access")

    # Public job discovery policies can also apply to a recruiter with a candidate profile.
    assigned_only = session.execute(text("""
        SELECT security.has_tenant_role(:tenant_id, 'recruiter')
           AND NOT (security.has_tenant_role(:tenant_id, 'tenant_admin')
                 OR security.has_tenant_role(:tenant_id, 'employer_admin'))
    """), {"tenant_id": tenant_id}).scalar_one()
    return tenant_id, assigned_only


STAGES = ("applied", "screening", "shortlisted", "interview", "offered", "joined", "rejected", "withdrawn")


@router.get("/progression")
def progression(
    days: int = Query(90, ge=1, le=365),
    session: Session = Depends(get_db_session),
    principal: Principal = Depends(get_current_principal),
    requested_tenant_id: UUID | None = Depends(get_requested_tenant_id),
):
    tenant, assigned = _analytics_scope(session, principal, requested_tenant_id)
    # The only interpolated identifiers are fixed stage keys, never input from a request.
    first_events = ", ".join(
        f"min(e.changed_at) FILTER (WHERE e.new_status_key='application_status.{stage}') AS {stage}"
        for stage in STAGES
    )
    counts = ", ".join(
        f"count({stage}) AS reached_{stage}, "
        f"count(*) FILTER (WHERE status='application_status.{stage}') AS current_{stage}"
        for stage in STAGES
    )
    record = session.execute(text(f"""
        WITH history AS (
          SELECT a.id,a.application_status_key AS status,count(e.id) AS events,{first_events}
          FROM recruitment.application a
          JOIN recruitment.job_requirement j ON (j.id,j.tenant_id)=(a.job_requirement_id,a.tenant_id)
          LEFT JOIN recruitment.application_status_event e ON e.application_id=a.id
           AND e.changed_at BETWEEN a.submitted_at AND now()
          WHERE a.tenant_id=:tenant_id AND j.deleted_at IS NULL
            AND (NOT :assigned_only OR security.is_assigned_job_member(j.id,j.tenant_id))
            AND a.submitted_at BETWEEN now()-:days * interval '24 hours' AND now()
          GROUP BY a.id,a.application_status_key
        )
        SELECT now() AS as_of,now()-:days * interval '24 hours' AS since,
          count(*) AS submitted,count(*) FILTER(WHERE events=0) AS missing,
          count(*) FILTER(WHERE shortlisted<=interview) AS shortlist_to_interview,
          count(*) FILTER(WHERE interview<=offered) AS interview_to_offer,
          count(*) FILTER(WHERE offered<=joined) AS offer_to_join,
          {counts}
        FROM history
    """), {"tenant_id":tenant, "assigned_only":assigned, "days":days}).mappings().one()
    return {
        "tenant_id": tenant,
        **{key:record[key] for key in ("as_of","since","submitted","missing","shortlist_to_interview",
                                      "interview_to_offer","offer_to_join")},
        "stages": [{"key":stage, "current":record[f"current_{stage}"], "reached":record[f"reached_{stage}"]}
                   for stage in STAGES],
    }


@router.get("/overview", response_model=AnalyticsOverview)
def get_analytics_overview(
    session: Session = Depends(get_db_session),
    principal: Principal = Depends(get_current_principal),
    requested_tenant_id: UUID | None = Depends(get_requested_tenant_id),
) -> dict[str, object]:
    tenant_id, assigned_only = _analytics_scope(session, principal, requested_tenant_id)
    params = {"tenant_id": tenant_id, "assigned_only": assigned_only}
    metrics_row = session.execute(
        text(
            """
            WITH visible_jobs AS (
                SELECT id, job_status_key
                FROM recruitment.job_requirement
                WHERE tenant_id = :tenant_id
                  AND (NOT :assigned_only OR security.is_assigned_job_member(id, tenant_id))
                  AND deleted_at IS NULL
            ),
            visible_applications AS (
                SELECT a.candidate_profile_id, a.application_status_key, a.submitted_at
                FROM recruitment.application a
                JOIN visible_jobs j ON j.id = a.job_requirement_id
                WHERE a.tenant_id = :tenant_id
            )
            SELECT
                now() AS snapshot_at,
                (SELECT count(*) FROM visible_jobs) AS total_jobs,
                (SELECT count(*) FROM visible_jobs
                  WHERE job_status_key = 'job_status.published') AS published_jobs,
                (SELECT count(*) FROM visible_applications) AS applications,
                (SELECT count(DISTINCT candidate_profile_id)
                   FROM visible_applications) AS unique_applicants,
                (SELECT count(DISTINCT candidate_profile_id) FROM visible_applications
                  WHERE application_status_key = 'application_status.joined') AS unique_joined_applicants,
                (SELECT count(*) FROM visible_applications
                  WHERE application_status_key = 'application_status.joined') AS joined,
                (SELECT count(*) FROM visible_applications
                  WHERE submitted_at >= now() - interval '30 days') AS applications_last_30_days
            """
        ),
        params,
    ).mappings().one()
    metrics = {key: int(value or 0) for key, value in metrics_row.items() if key != "snapshot_at"}

    metrics["registered_candidates"] = int(
        session.execute(
            text(
                """
                SELECT count(DISTINCT candidate_profile_id)
                FROM profile.candidate_tenant_affiliation
                WHERE tenant_id = :tenant_id
                  AND affiliation_status_key = 'affiliation_status.active'
                  AND (start_date IS NULL OR start_date <= CURRENT_DATE)
                  AND (end_date IS NULL OR end_date >= CURRENT_DATE)
                  AND NOT security.is_blocked_from_candidate(candidate_profile_id)
                """
            ),
            params,
        ).scalar_one()
        or 0
    )
    metrics["applications_per_job"] = round(
        metrics["applications"] / metrics["total_jobs"], 2
    ) if metrics["total_jobs"] else 0
    median_days_to_join = session.execute(
        text(
            """
            SELECT percentile_cont(0.5) WITHIN GROUP (
                       ORDER BY extract(epoch FROM joined.joined_at - joined.submitted_at) / 86400.0
                   ) AS median_days
            FROM (
                SELECT a.id, a.submitted_at, min(e.changed_at) AS joined_at
                FROM recruitment.application a
                JOIN recruitment.job_requirement j
                  ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
                JOIN recruitment.application_status_event e
                  ON e.application_id = a.id
                 AND e.new_status_key = 'application_status.joined'
                WHERE a.tenant_id = :tenant_id AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id))
                  AND j.deleted_at IS NULL
                GROUP BY a.id, a.submitted_at
            ) AS joined
            """
        ),
        params,
    ).scalar_one()
    metrics["median_days_to_join"] = (
        float(median_days_to_join) if median_days_to_join is not None else None
    )

    status_rows = session.execute(
        text(
            """
            SELECT split_part(a.application_status_key, '.', 2) AS label, count(*) AS value
            FROM recruitment.application a
            JOIN recruitment.job_requirement j
              ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
            WHERE a.tenant_id = :tenant_id AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id)) AND j.deleted_at IS NULL
            GROUP BY a.application_status_key
            ORDER BY value DESC, label
            """
        ),
        params,
    ).mappings().all()
    applications_by_month = session.execute(
        text(
            """
            SELECT to_char(date_trunc('month', a.submitted_at AT TIME ZONE 'UTC'), 'Mon YYYY') AS label,
                   count(*) AS value,
                   date_trunc('month', a.submitted_at AT TIME ZONE 'UTC') AS month_sort
            FROM recruitment.application a
            JOIN recruitment.job_requirement j
              ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
            WHERE a.tenant_id = :tenant_id AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id))
              AND j.deleted_at IS NULL
              AND a.submitted_at >= (date_trunc('month', now() AT TIME ZONE 'UTC') - interval '11 months') AT TIME ZONE 'UTC'
            GROUP BY date_trunc('month', a.submitted_at AT TIME ZONE 'UTC')
            ORDER BY month_sort
            """
        ),
        params,
    ).mappings().all()
    registrations_by_month = session.execute(
        text(
            """
            SELECT to_char(date_trunc('month', created_at AT TIME ZONE 'UTC'), 'Mon YYYY') AS label,
                   count(DISTINCT candidate_profile_id) AS value,
                   date_trunc('month', created_at AT TIME ZONE 'UTC') AS month_sort
            FROM profile.candidate_tenant_affiliation
            WHERE tenant_id = :tenant_id
              AND affiliation_status_key = 'affiliation_status.active'
              AND (start_date IS NULL OR start_date <= CURRENT_DATE)
              AND (end_date IS NULL OR end_date >= CURRENT_DATE)
              AND NOT security.is_blocked_from_candidate(candidate_profile_id)
              AND created_at >= (date_trunc('month', now() AT TIME ZONE 'UTC') - interval '11 months') AT TIME ZONE 'UTC'
            GROUP BY date_trunc('month', created_at AT TIME ZONE 'UTC')
            ORDER BY month_sort
            """
        ),
        params,
    ).mappings().all()
    employment_rows = session.execute(
        text(
            """
            SELECT initcap(replace(split_part(employment_type_key, '.', 2), '_', ' ')) AS label,
                   count(*) AS value
            FROM recruitment.job_requirement
            WHERE tenant_id = :tenant_id
              AND (NOT :assigned_only OR security.is_assigned_job_member(id, tenant_id))
              AND job_status_key = 'job_status.published'
              AND deleted_at IS NULL
            GROUP BY employment_type_key
            ORDER BY value DESC, label
            """
        ),
        params,
    ).mappings().all()
    job_status_rows = session.execute(
        text(
            """
            SELECT split_part(job_status_key, '.', 2) AS label, count(*) AS value
            FROM recruitment.job_requirement
            WHERE tenant_id = :tenant_id
              AND (NOT :assigned_only OR security.is_assigned_job_member(id, tenant_id)) AND deleted_at IS NULL
            GROUP BY job_status_key
            ORDER BY value DESC, label
            """
        ),
        params,
    ).mappings().all()
    city_rows = session.execute(
        text(
            """
            SELECT coalesce(nullif(btrim(city_name), ''), 'Location not specified') AS label,
                   count(*) AS value
            FROM recruitment.job_requirement
            WHERE tenant_id = :tenant_id
              AND (NOT :assigned_only OR security.is_assigned_job_member(id, tenant_id))
              AND job_status_key = 'job_status.published'
              AND deleted_at IS NULL
            GROUP BY coalesce(nullif(btrim(city_name), ''), 'Location not specified')
            ORDER BY value DESC, label
            LIMIT 10
            """
        ),
        params,
    ).mappings().all()
    category_months = session.execute(
        text("""
            WITH classified AS MATERIALIZED (
                SELECT j.id, j.tenant_id,
                       CASE
                         WHEN j.title ~* '(^|[^a-z])(hardware|firmware|embedded|electronics|pcb|vlsi|fpga)([^a-z]|$)' THEN 'Hardware'
                         WHEN j.title ~* '(^|[^a-z])(data|ai|ml|machine learning|analytics)([^a-z]|$)' THEN 'Data & AI'
                         WHEN j.title ~* '(^|[^a-z])(software|developer|backend|frontend|full[ -]?stack|devops|sde|programmer)([^a-z]|$)' THEN 'Software'
                         WHEN j.title ~* '(^|[^a-z])(designer|ux|ui)([^a-z]|$)' THEN 'Design'
                         WHEN j.title ~* '(^|[^a-z])(finance|financial|accountant|audit)([^a-z]|$)' THEN 'Finance'
                         WHEN j.title ~* '(^|[^a-z])(sales|business development)([^a-z]|$)' THEN 'Sales'
                         WHEN j.title ~* '(^|[^a-z])(operations|logistics|supply chain)([^a-z]|$)' THEN 'Operations'
                         ELSE 'Unclassified'
                       END AS label
                FROM recruitment.job_requirement j
                WHERE j.tenant_id = :tenant_id AND j.deleted_at IS NULL
                  AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id))
            )
            SELECT to_char(a.submitted_at AT TIME ZONE 'UTC', 'YYYY-MM') AS month,
                   j.label, count(*) AS value,
                   count(*) FILTER (WHERE a.application_status_key = 'application_status.joined') AS joined
            FROM recruitment.application a
            JOIN classified j ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
            WHERE a.tenant_id = :tenant_id
            GROUP BY 1, 2 ORDER BY 1, 2
        """), params,
    ).mappings().all()
    category_rows = session.execute(
        text(
            """
            SELECT initcap(replace(split_part(job_category_key, '.', 2), '_', ' ')) AS label,
                   count(*) AS value
            FROM recruitment.job_requirement
            WHERE tenant_id = :tenant_id
              AND (NOT :assigned_only OR security.is_assigned_job_member(id, tenant_id))
              AND job_status_key = 'job_status.published'
              AND deleted_at IS NULL
            GROUP BY job_category_key
            ORDER BY value DESC, label
            """
        ),
        params,
    ).mappings().all()
    source_rows = session.execute(
        text(
            """
            SELECT initcap(replace(split_part(a.application_source_key, '.', 2), '_', ' ')) AS label,
                   count(*) AS value,
                   count(*) FILTER (WHERE a.application_status_key = 'application_status.joined') AS joined,
                   count(*) FILTER (WHERE a.application_status_key = 'application_status.applied'
                       AND a.submitted_at < now() - interval '7 days') AS aged_applied,
                   count(*) FILTER (WHERE a.submitted_at >= now() - interval '30 days') AS recent,
                   count(*) FILTER (WHERE a.submitted_at >= now() - interval '30 days'
                       AND a.application_status_key = 'application_status.joined') AS recent_joined,
                   count(*) FILTER (WHERE a.submitted_at >= now() - interval '30 days'
                       AND a.application_status_key = 'application_status.applied'
                       AND a.submitted_at < now() - interval '7 days') AS recent_aged_applied
            FROM recruitment.application a
            JOIN recruitment.job_requirement j
              ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
            WHERE a.tenant_id = :tenant_id AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id)) AND j.deleted_at IS NULL
            GROUP BY a.application_source_key
            ORDER BY value DESC, label
            """
        ),
        params,
    ).mappings().all()
    top_job_rows = session.execute(
        text(
            """
            SELECT j.title,
                   coalesce(nullif(btrim(j.city_name), ''), 'Location not specified') AS city,
                   split_part(j.job_status_key, '.', 2) AS status,
                   count(a.id) AS applications,
                   count(a.id) FILTER (
                       WHERE a.application_status_key = 'application_status.joined'
                   ) AS joined
            FROM recruitment.job_requirement j
            LEFT JOIN recruitment.application a
              ON a.job_requirement_id = j.id AND a.tenant_id = j.tenant_id
            WHERE j.tenant_id = :tenant_id AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id)) AND j.deleted_at IS NULL
            GROUP BY j.id, j.title, j.city_name, j.job_status_key
            ORDER BY applications DESC, j.title
            LIMIT 10
            """
        ),
        params,
    ).mappings().all()
    skill_rows = session.execute(
        text(
            """
            SELECT s.canonical_name AS label, count(DISTINCT j.id) AS value
            FROM recruitment.job_requirement j
            JOIN recruitment.job_skill js ON js.job_requirement_id = j.id
            JOIN master.skill s ON s.id = js.skill_id
            WHERE j.tenant_id = :tenant_id AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id))
              AND j.job_status_key = 'job_status.published'
              AND j.deleted_at IS NULL
              AND js.is_required
            GROUP BY s.canonical_name
            ORDER BY value DESC, label
            LIMIT 10
            """
        ),
        params,
    ).mappings().all()
    missing_history = session.execute(
        text(
            """
            SELECT count(*)
            FROM recruitment.application a
            JOIN recruitment.job_requirement j
              ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
            WHERE a.tenant_id = :tenant_id AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id))
              AND j.deleted_at IS NULL
              AND NOT EXISTS (
                  SELECT 1
                  FROM recruitment.application_status_event e
                  WHERE e.application_id = a.id
              )
            """
        ),
        params,
    ).scalar_one()

    return {
        "scope": "tenant",
        "tenant_id": str(tenant_id),
        "snapshot_at": metrics_row["snapshot_at"],
        "metrics": metrics,
        "applications_by_status": _chart_rows(status_rows),
        "applications_by_month": _chart_rows(applications_by_month),
        "applications_by_source": [dict(row) for row in source_rows],
        "registrations_by_month": _chart_rows(registrations_by_month),
        "jobs_by_status": _chart_rows(job_status_rows),
        "jobs_by_employment_type": _chart_rows(employment_rows),
        "jobs_by_city": _chart_rows(city_rows),
        "category_months": [dict(row) for row in category_months],
        "jobs_by_category": _chart_rows(category_rows),
        "top_skills_in_demand": _chart_rows(skill_rows),
        "top_jobs_by_applications": [
            {
                "title": str(row["title"]),
                "city": str(row["city"]),
                "status": str(row["status"]),
                "applications": int(row["applications"] or 0),
                "joined": int(row["joined"] or 0),
            }
            for row in top_job_rows
        ],
        "data_quality": {
            "applications_missing_status_history": int(missing_history or 0),
        },
    }
