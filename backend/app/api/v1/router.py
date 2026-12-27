from fastapi import APIRouter

from sqlalchemy import text
from sqlalchemy.orm import Session

from app.auth.dependencies import STAFF_SESSION
from app.api.v1.campus import router as campus_router
from app.api.v1.analytics import router as analytics_router
from app.api.v1.operations import router as operations_router
from app.api.v1.marketplace import router as marketplace_router
from app.api.v1.hiring import router as hiring_router

router = APIRouter(prefix="/api/v1")
router.include_router(analytics_router)
router.include_router(hiring_router)
router.include_router(campus_router)
router.include_router(marketplace_router)
router.include_router(operations_router)


@router.get("/me", tags=["identity"])
def get_me(session: Session = STAFF_SESSION) -> dict[str, int | None]:
    """Return only the signed-in person's counts. Null means no matching profile."""
    row = session.execute(text("""
        SELECT
          (SELECT CASE WHEN security.current_tenant_id() IS NOT NULL THEN count(a.id) END FROM profile.candidate_profile p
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
