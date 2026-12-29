from collections.abc import Mapping, Sequence
from datetime import datetime
from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.auth.dependencies import get_current_principal, STAFF_SESSION, get_requested_tenant_id
from app.core.exceptions import AuthorizationError
from app.auth.principal import Principal

router = APIRouter(prefix="/analytics", tags=["analytics"])


HiringRole = Literal["recruiter", "employer_admin", "tenant_admin"]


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
    reference: str
    positions: int
    title: str
    city: str
    status: str
    applications: int
    joined: int


class AnalyticsMetrics(BaseModel):
    registered_candidates: int | None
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


class OpenJobBand(BaseModel):
    start_day: int
    jobs: int
    without_applications: int


class OpenJobAge(BaseModel):
    missing_date: int
    scheduled: int
    expired: int
    at_capacity: int
    over_capacity: int
    bands: list[OpenJobBand]


class AnalyticsOverview(BaseModel):
    scope: Literal["tenant"]
    report_role: HiringRole
    tenant_id: UUID
    snapshot_at: datetime
    metrics: AnalyticsMetrics
    open_job_age: OpenJobAge | None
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


# The UI requests one role per report. Never fall back to another grant
# if that specific role has been revoked. Legacy clients without a role
# default to assignments first, including on multi-role accounts.
REPORT_ACCESS = text("""
    SELECT CASE
        WHEN (CAST(:role AS text) IS NULL OR CAST(:role AS text) = 'recruiter')
         AND security.has_tenant_role(:tenant_id, 'recruiter') THEN 'recruiter'
        WHEN (CAST(:role AS text) IS NULL OR CAST(:role AS text) = 'employer_admin')
         AND security.has_tenant_role(:tenant_id, 'employer_admin') THEN 'employer_admin'
        WHEN (CAST(:role AS text) IS NULL OR CAST(:role AS text) = 'tenant_admin')
         AND security.has_tenant_role(:tenant_id, 'tenant_admin') THEN 'tenant_admin'
    END
""")


def _analytics_scope(session: Session, principal: Principal, requested_tenant_id: UUID | None,
                     role: HiringRole | None):
    tenant_id = requested_tenant_id or principal.tenant_id
    if tenant_id is None:
        raise AuthorizationError("A tenant workspace is required for analytics")
    granted = session.execute(REPORT_ACCESS, {"tenant_id": tenant_id, "role": role}).scalar_one()
    if granted is None:
        raise AuthorizationError("Your workspace role does not allow analytics access")
    return tenant_id, granted


STAGES = ("applied", "screening", "shortlisted", "interview", "offered", "joined", "rejected", "withdrawn")


# Stage identifiers are fixed constants. The caller supplies only bound parameters.
# Ordered event positions distinguish events written at the same transaction timestamp.
def _progression_sql():
    arrivals = ", ".join(
        f"min(position) FILTER (WHERE stage='application_status.{stage}') AS {stage}"
        for stage in STAGES
    )
    last = ", ".join(
        f"max(position) FILTER (WHERE stage='application_status.{stage}') AS last_{stage}"
        for stage in ("shortlisted", "interview", "offered", "joined")
    )
    counts = ", ".join(
        f"count({stage}) AS reached_{stage}, "
        f"count(*) FILTER (WHERE status='application_status.{stage}') AS current_{stage}"
        for stage in STAGES
    )
    return text(f"""
        WITH jobs AS (
          SELECT j.id,j.tenant_id,
                 CASE WHEN j.job_status_key <> 'job_status.draft'
                       AND j.published_at BETWEEN now()-:days * interval '24 hours' AND now()
                      THEN j.published_at END AS posted
          FROM recruitment.job_requirement j
          WHERE j.tenant_id=:tenant_id AND j.deleted_at IS NULL
            AND (NOT :assigned_only OR security.is_assigned_job_member(j.id,j.tenant_id))
        ), ordered AS (
          SELECT a.id,a.application_status_key AS status,a.submitted_at,
                 j.id AS job_id,j.posted,e.id AS event_id,e.changed_at,e.previous_status_key,
                 e.new_status_key AS stage,
                 row_number() OVER (PARTITION BY a.id ORDER BY e.changed_at,e.id) AS position
          FROM recruitment.application a
          JOIN jobs j ON (j.id,j.tenant_id)=(a.job_requirement_id,a.tenant_id)
          LEFT JOIN recruitment.application_status_event e ON e.application_id=a.id
           AND e.changed_at BETWEEN a.submitted_at AND now()
          WHERE a.tenant_id=:tenant_id
            AND a.submitted_at BETWEEN now()-:days * interval '24 hours' AND now()
        ), history AS (
          SELECT id,status,submitted_at,job_id,posted,count(event_id) AS events,
                 min(changed_at) FILTER (WHERE stage='application_status.joined') AS joined_at,
                 min(changed_at) FILTER (WHERE previous_status_key IS NOT NULL
                     AND previous_status_key <> stage) AS first_change,
                 {arrivals}, {last}
          FROM ordered
          GROUP BY id,status,submitted_at,job_id,posted
        ), firsts AS (
          SELECT job_id, min(submitted_at) AS first_application, min(joined_at) AS first_join
          FROM history WHERE submitted_at >= posted GROUP BY job_id
        ), posting_times AS (
          SELECT now()-j.posted AS age,
                 f.first_application-j.posted AS to_application,
                 f.first_join-j.posted AS to_join
          FROM jobs j LEFT JOIN firsts f ON f.job_id=j.id WHERE j.posted IS NOT NULL
        ), milestones AS (
          SELECT d.day, count(t.age) AS eligible,
                 count(*) FILTER (WHERE t.to_application <= d.day * interval '24 hours') AS applied,
                 count(*) FILTER (WHERE t.to_join <= d.day * interval '24 hours') AS joined
          FROM (VALUES (7),(14),(30),(60)) d(day)
          LEFT JOIN posting_times t ON t.age >= d.day * interval '24 hours'
          GROUP BY d.day
        ), classified AS (
          SELECT *, first_change IS NULL AND status='application_status.applied'
                    AND applied IS NOT NULL AS waiting
          FROM history
        )
        SELECT now() AS as_of,now()-:days * interval '24 hours' AS since,
          count(*) AS submitted,count(*) FILTER(WHERE events=0) AS missing,
          count(*) FILTER(WHERE screening < last_shortlisted) AS screen_to_shortlist,
          count(*) FILTER(WHERE shortlisted < last_interview) AS shortlist_to_interview,
          count(*) FILTER(WHERE interview < last_offered) AS interview_to_offer,
          count(*) FILTER(WHERE offered < last_joined) AS offer_to_join,
          count(first_change) AS changed,
          percentile_cont(0.5) WITHIN GROUP (
            ORDER BY extract(epoch FROM first_change - submitted_at) / 3600.0
          ) AS median_hours,
          count(*) FILTER(WHERE waiting) AS waiting,
          count(*) FILTER(WHERE waiting AND submitted_at < now()-interval '168 hours') AS overdue,
          max(extract(epoch FROM now()-submitted_at) / 3600.0)
            FILTER(WHERE waiting)::double precision AS oldest_hours,
          (SELECT count(*) FROM posting_times) AS posted_jobs,
          count(*) FILTER(WHERE submitted_at >= posted) AS post_applications,
          (SELECT count(*) FROM firsts) AS jobs_with_applications,
          (SELECT json_build_object(
             'joined_jobs', count(to_join),
             'median_application_hours', percentile_cont(0.5) WITHIN GROUP (
               ORDER BY extract(epoch FROM to_application) / 3600.0),
             'median_join_hours', percentile_cont(0.5) WITHIN GROUP (
               ORDER BY extract(epoch FROM to_join) / 3600.0),
             'milestones', (SELECT json_agg(m ORDER BY m.day) FROM milestones m)
           ) FROM posting_times) AS speed,
          {counts}
        FROM classified
    """)


PROGRESSION = _progression_sql()


@router.get("/progression")
def progression(
    days: int = Query(90, ge=1, le=365),
    session: Session = STAFF_SESSION,
    principal: Principal = Depends(get_current_principal),
    requested_tenant_id: UUID | None = Depends(get_requested_tenant_id),
    role: HiringRole | None = None,
):
    tenant, granted = _analytics_scope(session, principal, requested_tenant_id, role)
    record = session.execute(
        PROGRESSION, {"tenant_id": tenant, "assigned_only": granted == "recruiter", "days": days}
    ).mappings().one()
    return {
        "tenant_id": tenant,
        "report_role": granted,
        "response": {key: record[key] for key in
                     ("changed", "median_hours", "waiting", "overdue", "oldest_hours")},
        "postings": {key: record[key] for key in
                     ("posted_jobs", "post_applications", "jobs_with_applications")},
        "speed": record["speed"],
        **{key: record[key] for key in ("as_of", "since", "submitted", "missing", "screen_to_shortlist",
                                        "shortlist_to_interview", "interview_to_offer", "offer_to_join")},
        "stages": [{"key":stage, "current":record[f"current_{stage}"], "reached":record[f"reached_{stage}"]}
                   for stage in STAGES],
    }


TOP_JOBS = text("""
    SELECT j.public_id AS reference, j.title, j.positions_available AS positions,
           coalesce(nullif(btrim(j.city_name), ''), 'Location not specified') AS city,
           split_part(j.job_status_key, '.', 2) AS status,
           count(a.id) AS applications,
           count(a.id) FILTER (
               WHERE a.application_status_key = 'application_status.joined'
           ) AS joined
    FROM recruitment.job_requirement j
    LEFT JOIN recruitment.application a
      ON a.job_requirement_id = j.id AND a.tenant_id = j.tenant_id AND a.submitted_at <= now()
    WHERE j.tenant_id = :tenant_id AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id)) AND j.deleted_at IS NULL
    GROUP BY j.id, j.public_id, j.positions_available, j.title, j.city_name, j.job_status_key
    ORDER BY applications DESC, j.title, j.public_id
    LIMIT 10
""")


# Use the same scoped applications for totals and capacity. Counting a join
# against a job and counting interest since its last publication are distinct.
OVERVIEW_TOTALS = text("""
    WITH visible_jobs AS (
        SELECT j.id, j.job_status_key, j.published_at, j.application_deadline, j.positions_available
        FROM recruitment.job_requirement j
        WHERE j.tenant_id = :tenant_id AND j.deleted_at IS NULL
          AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id))
    ), visible_applications AS (
        SELECT a.candidate_profile_id, a.job_requirement_id, a.submitted_at,
               a.application_status_key = 'application_status.joined' AS joined
        FROM recruitment.application a
        JOIN visible_jobs j ON j.id = a.job_requirement_id
        WHERE a.tenant_id = :tenant_id AND a.submitted_at <= now()
    ), per_job AS (
        SELECT job_requirement_id, count(*) FILTER (WHERE joined) AS taken,
               max(submitted_at) AS latest
        FROM visible_applications GROUP BY job_requirement_id
    ), published AS (
        SELECT CASE
                 WHEN j.published_at IS NULL THEN 'missing_date'
                 WHEN j.published_at > now() THEN 'scheduled'
                 WHEN j.application_deadline < now() THEN 'expired'
                 WHEN p.taken = j.positions_available THEN 'at_capacity'
                 WHEN p.taken > j.positions_available THEN 'over_capacity'
               END AS excluded,
               CASE
                 WHEN j.published_at < now() - interval '2160 hours' THEN 90
                 WHEN j.published_at < now() - interval '1440 hours' THEN 60
                 WHEN j.published_at < now() - interval '720 hours' THEN 30
                 WHEN j.published_at < now() - interval '168 hours' THEN 7
                 ELSE 0
               END AS bucket,
               p.latest IS NULL OR p.latest < j.published_at AS quiet
        FROM visible_jobs j LEFT JOIN per_job p ON p.job_requirement_id = j.id
        WHERE j.job_status_key = 'job_status.published'
    ), bands AS (
        SELECT d.start_day, count(p.bucket) AS jobs,
               count(*) FILTER (WHERE quiet) AS without_applications
        FROM (VALUES (0),(7),(30),(60),(90)) d(start_day)
        LEFT JOIN published p ON p.excluded IS NULL AND p.bucket = d.start_day GROUP BY d.start_day
    )
    SELECT now() AS snapshot_at,
           (SELECT count(*) FROM visible_jobs) AS total_jobs,
           (SELECT count(*) FROM published) AS published_jobs,
           count(*) AS applications,
           count(DISTINCT candidate_profile_id) AS unique_applicants,
           count(DISTINCT candidate_profile_id) FILTER (WHERE joined) AS unique_joined_applicants,
           count(*) FILTER (WHERE joined) AS joined,
           count(*) FILTER (WHERE submitted_at >= now() - interval '720 hours') AS applications_last_30_days,
           CASE WHEN :assigned_only OR security.has_tenant_role(:tenant_id, 'tenant_admin')
                  OR security.has_tenant_role(:tenant_id, 'employer_admin')
           THEN (SELECT json_build_object(
               'missing_date', count(*) FILTER (WHERE excluded = 'missing_date'),
               'scheduled', count(*) FILTER (WHERE excluded = 'scheduled'),
               'expired', count(*) FILTER (WHERE excluded = 'expired'),
               'at_capacity', count(*) FILTER (WHERE excluded = 'at_capacity'),
               'over_capacity', count(*) FILTER (WHERE excluded = 'over_capacity'),
               'bands', (SELECT json_agg(b ORDER BY b.start_day) FROM bands b)
           ) FROM published) END AS open_job_age
    FROM visible_applications
""")


@router.get("/overview", response_model=AnalyticsOverview)
def get_analytics_overview(
    session: Session = STAFF_SESSION,
    principal: Principal = Depends(get_current_principal),
    requested_tenant_id: UUID | None = Depends(get_requested_tenant_id),
    role: HiringRole | None = None,
) -> dict[str, object]:
    tenant_id, granted = _analytics_scope(session, principal, requested_tenant_id, role)
    assigned_only = granted == "recruiter"
    params = {"tenant_id": tenant_id, "assigned_only": assigned_only}
    metrics_row = session.execute(OVERVIEW_TOTALS, params).mappings().one()
    metrics = {key: int(value or 0) for key, value in metrics_row.items()
               if key not in ("snapshot_at", "open_job_age")}

    # Affiliations are tenant-wide and cannot be attributed to assigned jobs.
    metrics["registered_candidates"] = None if assigned_only else int(
        session.execute(
            text(
                """
                SELECT count(DISTINCT candidate_profile_id)
                FROM profile.candidate_tenant_affiliation
                WHERE tenant_id = :tenant_id
                  AND affiliation_status_key = 'affiliation_status.active' AND created_at <= now()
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
                 AND e.changed_at BETWEEN a.submitted_at AND now()
                WHERE a.tenant_id = :tenant_id AND a.submitted_at <= now() AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id))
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
            WHERE a.tenant_id = :tenant_id AND a.submitted_at <= now() AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id)) AND j.deleted_at IS NULL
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
            WHERE a.tenant_id = :tenant_id AND a.submitted_at <= now() AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id))
              AND j.deleted_at IS NULL
              AND a.submitted_at >= (date_trunc('month', now() AT TIME ZONE 'UTC') - interval '11 months') AT TIME ZONE 'UTC'
            GROUP BY date_trunc('month', a.submitted_at AT TIME ZONE 'UTC')
            ORDER BY month_sort
            """
        ),
        params,
    ).mappings().all()
    registrations_by_month = [] if assigned_only else session.execute(
        text(
            """
            SELECT to_char(date_trunc('month', created_at AT TIME ZONE 'UTC'), 'Mon YYYY') AS label,
                   count(DISTINCT candidate_profile_id) AS value,
                   date_trunc('month', created_at AT TIME ZONE 'UTC') AS month_sort
            FROM profile.candidate_tenant_affiliation
            WHERE tenant_id = :tenant_id
              AND affiliation_status_key = 'affiliation_status.active' AND created_at <= now()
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
            WHERE a.tenant_id = :tenant_id AND a.submitted_at <= now()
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
                       AND a.submitted_at < now() - interval '168 hours') AS aged_applied,
                   count(*) FILTER (WHERE a.submitted_at >= now() - interval '720 hours') AS recent,
                   count(*) FILTER (WHERE a.submitted_at >= now() - interval '720 hours'
                       AND a.application_status_key = 'application_status.joined') AS recent_joined,
                   count(*) FILTER (WHERE a.submitted_at >= now() - interval '720 hours'
                       AND a.application_status_key = 'application_status.applied'
                       AND a.submitted_at < now() - interval '168 hours') AS recent_aged_applied
            FROM recruitment.application a
            JOIN recruitment.job_requirement j
              ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
            WHERE a.tenant_id = :tenant_id AND a.submitted_at <= now() AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id)) AND j.deleted_at IS NULL
            GROUP BY a.application_source_key
            ORDER BY value DESC, label
            """
        ),
        params,
    ).mappings().all()
    top_job_rows = session.execute(TOP_JOBS, params).mappings().all()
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
            WHERE a.tenant_id = :tenant_id AND a.submitted_at <= now() AND (NOT :assigned_only OR security.is_assigned_job_member(j.id, j.tenant_id))
              AND j.deleted_at IS NULL
              AND NOT EXISTS (
                  SELECT 1
                  FROM recruitment.application_status_event e
                  WHERE e.application_id = a.id
                    AND e.changed_at BETWEEN a.submitted_at AND now()
              )
            """
        ),
        params,
    ).scalar_one()

    return {
        "scope": "tenant",
        "report_role": granted,
        "tenant_id": str(tenant_id),
        "snapshot_at": metrics_row["snapshot_at"],
        "metrics": metrics,
        "open_job_age": metrics_row["open_job_age"],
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
                "reference": str(row["reference"]),
                "positions": int(row["positions"]),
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
