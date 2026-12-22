from uuid import UUID

from fastapi import APIRouter, Depends

from sqlalchemy import text
from sqlalchemy.orm import Session

from app.auth.dependencies import get_db_session
from app.api.v1.analytics import router as analytics_router
from app.auth.dependencies import get_current_principal
from app.auth.principal import Principal
from app.core.exceptions import ServiceUnavailableError

router = APIRouter(prefix="/api/v1")
router.include_router(analytics_router)


def _not_implemented() -> ServiceUnavailableError:
    return ServiceUnavailableError("Endpoint contract registered; service implementation pending Phase 2A")


@router.get("/me", tags=["identity"])
def get_me(session: Session = Depends(get_db_session)) -> dict[str, int | None]:
    """Return only the signed-in person's counts. Null means no matching profile."""
    row = session.execute(text("""
        SELECT
          (SELECT count(a.id) FROM profile.candidate_profile p
           LEFT JOIN recruitment.application a ON a.candidate_profile_id = p.id
           WHERE p.user_account_id = security.current_user_id() AND p.deleted_at IS NULL
           GROUP BY p.id) AS applications,
          (SELECT count(g.id) FROM gig.gig_worker_profile w
           LEFT JOIN gig.gig_assignment g ON g.gig_worker_profile_id = w.id
           WHERE w.user_account_id = security.current_user_id()
           GROUP BY w.id) AS gig_assignments,
          CASE WHEN security.has_tenant_role(security.current_tenant_id(), 'recruiter')
          THEN (SELECT count(DISTINCT m.job_requirement_id) FROM recruitment.job_team_member m
                JOIN recruitment.job_requirement j ON j.id = m.job_requirement_id
                  AND j.tenant_id = m.tenant_id AND j.deleted_at IS NULL
                WHERE m.user_account_id = security.current_user_id()
                  AND m.tenant_id = security.current_tenant_id() AND m.revoked_at IS NULL)
          END AS assigned_jobs
    """)).mappings().one()
    return dict(row)


@router.get("/tenants", tags=["identity"])
def list_tenants(_principal: Principal = Depends(get_current_principal)) -> dict[str, str]:
    raise _not_implemented()


@router.get("/candidates/me", tags=["candidates"])
def get_my_candidate_profile(_principal: Principal = Depends(get_current_principal)) -> dict[str, str]:
    raise _not_implemented()


@router.patch("/candidates/me", tags=["candidates"])
def update_my_candidate_profile(_principal: Principal = Depends(get_current_principal)) -> dict[str, str]:
    raise _not_implemented()


@router.get("/jobs", tags=["recruitment"])
def search_published_jobs(_principal: Principal = Depends(get_current_principal)) -> dict[str, str]:
    raise _not_implemented()


@router.get("/jobs/{job_id}", tags=["recruitment"])
def get_job_detail(job_id: UUID, _principal: Principal = Depends(get_current_principal)) -> dict[str, str]:
    raise _not_implemented()


@router.post("/jobs/{job_id}/applications", tags=["recruitment"])
def apply_for_job(job_id: UUID, _principal: Principal = Depends(get_current_principal)) -> dict[str, str]:
    raise _not_implemented()


@router.get("/applications/me", tags=["recruitment"])
def list_my_applications(_principal: Principal = Depends(get_current_principal)) -> dict[str, str]:
    raise _not_implemented()


@router.get("/recruiter/jobs", tags=["recruitment"])
def list_recruiter_jobs(_principal: Principal = Depends(get_current_principal)) -> dict[str, str]:
    raise _not_implemented()


@router.get("/recruiter/jobs/{job_id}/applications", tags=["recruitment"])
def list_recruiter_job_applications(
    job_id: UUID, _principal: Principal = Depends(get_current_principal)
) -> dict[str, str]:
    raise _not_implemented()
