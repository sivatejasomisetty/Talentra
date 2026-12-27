from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from app.core.logging import correlation_id_var


class AppError(Exception):
    def __init__(self, status_code: int, code: str, message: str) -> None:
        self.status_code = status_code
        self.code = code
        self.message = message
        super().__init__(message)


class AuthenticationError(AppError):
    def __init__(self, message: str = "Authentication required") -> None:
        super().__init__(401, "authentication_error", message)


class AuthorizationError(AppError):
    def __init__(self, message: str = "Forbidden") -> None:
        super().__init__(403, "authorization_error", message)


class ServiceUnavailableError(AppError):
    def __init__(self, message: str = "Service unavailable") -> None:
        super().__init__(503, "service_unavailable", message)


def register_exception_handlers(app: FastAPI) -> None:
    @app.exception_handler(AppError)
    async def handle_app_error(_request: Request, exc: AppError) -> JSONResponse:
        return JSONResponse(
            status_code=exc.status_code,
            content={
                "error": {
                    "code": exc.code,
                    "message": exc.message,
                    "correlation_id": correlation_id_var.get(),
                }
            },
        )

    @app.exception_handler(RequestValidationError)
    async def handle_invalid_request(request: Request, _exc: RequestValidationError) -> JSONResponse:
        # Validation errors can include the full submitted field (or request body).
        return await handle_app_error(
            request, AppError(422, "invalid_request", "Check required fields and input formats")
        )

    @app.exception_handler(Exception)
    async def handle_unexpected_error(_request: Request, _exc: Exception) -> JSONResponse:
        cid = getattr(_request.state, "correlation_id", "-")
        return JSONResponse(
            status_code=500,
            headers={"Cache-Control": "no-store", "X-Correlation-Id": cid},
            content={
                "error": {
                    "code": "internal_error",
                    "message": "An unexpected error occurred.",
                    "correlation_id": cid,
                }
            },
        )
