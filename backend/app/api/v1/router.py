from uuid import UUID

from fastapi import APIRouter, Depends

from app.api.v1.analytics import router as analytics_router
from app.auth.dependencies import get_current_principal
from app.auth.principal import Principal
from app.core.exceptions import ServiceUnavailableError

router = APIRouter(prefix="/api/v1")
router.include_router(analytics_router)


def _not_implemented() -> ServiceUnavailableError:
    return ServiceUnavailableError("Endpoint contract registered; service implementation pending Phase 2A")


@router.get("/me", tags=["identity"])
def get_me(_principal: Principal = Depends(get_current_principal)) -> dict[str, str]:
    raise _not_implemented()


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
