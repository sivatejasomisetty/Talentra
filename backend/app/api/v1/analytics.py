from collections.abc import Mapping, Sequence
from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.auth.dependencies import get_current_principal, get_db_session, get_requested_tenant_id
from app.core.exceptions import AuthorizationError
from app.auth.principal import Principal

router = APIRouter(prefix="/analytics", tags=["analytics"])

def _chart_rows(rows: Sequence[Mapping[str, object]]) -> list[dict[str, str | int]]:
    return [{"label": str(row["label"]), "value": int(row["value"] or 0)} for row in rows]


@router.get("/overview")
def get_analytics_overview(
    session: Session = Depends(get_db_session),
    principal: Principal = Depends(get_current_principal),
    requested_tenant_id: UUID | None = Depends(get_requested_tenant_id),
) -> dict:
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

    params = {"tenant_id": tenant_id}
    metrics_row = session.execute(
        text(
            """
            WITH visible_jobs AS (
                SELECT id, job_status_key
                FROM recruitment.job_requirement
                WHERE tenant_id = :tenant_id
                  AND deleted_at IS NULL
            ),
            visible_applications AS (
                SELECT a.candidate_profile_id, a.application_status_key
                FROM recruitment.application a
                JOIN visible_jobs j ON j.id = a.job_requirement_id
                WHERE a.tenant_id = :tenant_id
            )
            SELECT
                (SELECT count(*) FROM visible_jobs) AS total_jobs,
                (SELECT count(*) FROM visible_jobs
                  WHERE job_status_key = 'job_status.published') AS published_jobs,
                (SELECT count(*) FROM visible_applications) AS applications,
                (SELECT count(DISTINCT candidate_profile_id)
                   FROM visible_applications) AS unique_applicants,
                (SELECT count(*) FROM visible_applications
                  WHERE application_status_key = 'application_status.joined') AS joined
            """
        ),
        params,
    ).mappings().one()
    metrics = {key: int(metrics_row[key] or 0) for key in metrics_row.keys()}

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

    status_rows = session.execute(
        text(
            """
            SELECT split_part(a.application_status_key, '.', 2) AS label, count(*) AS value
            FROM recruitment.application a
            JOIN recruitment.job_requirement j
              ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
            WHERE a.tenant_id = :tenant_id AND j.deleted_at IS NULL
            GROUP BY a.application_status_key
            ORDER BY value DESC, label
            """
        ),
        params,
    ).mappings().all()
    applications_by_month = session.execute(
        text(
            """
            SELECT to_char(date_trunc('month', a.submitted_at), 'Mon YYYY') AS label,
                   count(*) AS value,
                   date_trunc('month', a.submitted_at) AS month_sort
            FROM recruitment.application a
            JOIN recruitment.job_requirement j
              ON j.id = a.job_requirement_id AND j.tenant_id = a.tenant_id
            WHERE a.tenant_id = :tenant_id
              AND j.deleted_at IS NULL
              AND a.submitted_at >= date_trunc('month', CURRENT_DATE) - interval '11 months'
            GROUP BY date_trunc('month', a.submitted_at)
            ORDER BY month_sort
            """
        ),
        params,
    ).mappings().all()
    registrations_by_month = session.execute(
        text(
            """
            SELECT to_char(date_trunc('month', created_at), 'Mon YYYY') AS label,
                   count(DISTINCT candidate_profile_id) AS value,
                   date_trunc('month', created_at) AS month_sort
            FROM profile.candidate_tenant_affiliation
            WHERE tenant_id = :tenant_id
              AND affiliation_status_key = 'affiliation_status.active'
              AND (start_date IS NULL OR start_date <= CURRENT_DATE)
              AND (end_date IS NULL OR end_date >= CURRENT_DATE)
              AND NOT security.is_blocked_from_candidate(candidate_profile_id)
              AND created_at >= date_trunc('month', CURRENT_DATE) - interval '11 months'
            GROUP BY date_trunc('month', created_at)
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
              AND job_status_key = 'job_status.published'
              AND deleted_at IS NULL
            GROUP BY employment_type_key
            ORDER BY value DESC, label
            """
        ),
        params,
    ).mappings().all()
    skill_rows = session.execute(
        text(
            """
            SELECT s.canonical_name AS label, count(*) AS value
            FROM recruitment.job_requirement j
            JOIN recruitment.job_skill js ON js.job_requirement_id = j.id
            JOIN master.skill s ON s.id = js.skill_id
            WHERE j.tenant_id = :tenant_id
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
            WHERE a.tenant_id = :tenant_id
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
        "snapshot_at": datetime.now(timezone.utc).isoformat(),
        "metrics": metrics,
        "applications_by_status": _chart_rows(status_rows),
        "applications_by_month": _chart_rows(applications_by_month),
        "registrations_by_month": _chart_rows(registrations_by_month),
        "jobs_by_employment_type": _chart_rows(employment_rows),
        "top_skills_in_demand": _chart_rows(skill_rows),
        "data_quality": {
            "applications_missing_status_history": int(missing_history or 0),
        },
    }
