import uuid
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, Request, Response
from fastapi.responses import FileResponse

from app.api.v1.endpoints.health import router as health_router
from app.api.v1.router import router as v1_router
from app.auth.oidc import OIDCTokenVerifier
from app.core.config import Settings, get_settings
from app.core.exceptions import register_exception_handlers
from app.core.logging import configure_logging, correlation_id_var
from app.db.engine import create_db_engine
from app.db.session import create_session_factory


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
    settings: Settings = get_settings()
    configure_logging(settings.log_level)
    engine = create_db_engine(settings)
    app.state.engine = engine
    # Share provider key-set caching across requests. Each access token is still verified.
    app.state.token_verifier = OIDCTokenVerifier(settings)
    app.state.session_factory = create_session_factory(engine)
    try:
        yield
    finally:
        if engine is not None:
            engine.dispose()


def create_app() -> FastAPI:
    settings = get_settings()
    app = FastAPI(title=settings.app_name, version="0.1.0", lifespan=lifespan)
    dashboard_path = Path(__file__).resolve().parents[2] / "benchmarks" / "analytics_dashboard.html"

    @app.middleware("http")
    async def correlation_middleware(request: Request, call_next) -> Response:
        # An arbitrary caller-supplied string must never enter trace logs.
        try:
            cid = str(uuid.UUID(request.headers.get("X-Correlation-Id", "")))
        except ValueError:
            cid = str(uuid.uuid4())
        request.state.correlation_id = cid
        token = correlation_id_var.set(cid)
        try:
            response = await call_next(request)
            if request.url.path.startswith(("/api/", "/auth/")):
                response.headers["Cache-Control"] = "no-store"
            response.headers["X-Correlation-Id"] = cid
            return response
        finally:
            correlation_id_var.reset(token)

    register_exception_handlers(app)

    browser_lib = Path(__file__).resolve().parents[1] / "node_modules/oidc-client-ts/dist/browser/oidc-client-ts.min.js"

    @app.get("/auth/browser", include_in_schema=False)
    def browser_config() -> dict[str, str]:
        if not (settings.oidc_configured and settings.oidc_browser_client_id
                and settings.oidc_issuer.startswith("https://") and browser_lib.is_file()):
            return {}
        return {"authority": settings.oidc_issuer, "client_id": settings.oidc_browser_client_id,
                "audience": settings.oidc_audience}

    @app.get("/auth/client.js", include_in_schema=False)
    def browser_client() -> Response:
        if not browser_lib.is_file():
            return Response(status_code=404)
        return FileResponse(browser_lib, media_type="application/javascript")

    @app.get("/analytics", include_in_schema=False)
    def analytics_dashboard() -> FileResponse:
        response = FileResponse(dashboard_path)
        response.headers["Referrer-Policy"] = "no-referrer"
        response.headers["Content-Security-Policy"] = "frame-ancestors 'none'; base-uri 'none'; object-src 'none'"
        response.headers["Cache-Control"] = "no-store"
        return response

    app.include_router(health_router)
    app.include_router(v1_router)
    return app


app = create_app()
