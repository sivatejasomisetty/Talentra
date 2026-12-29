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
    app.state.browser_configured = bool(settings.browser_config)
    backend = Path(__file__).resolve().parents[1]
    dashboard_path = backend.parent / "benchmarks" / "analytics_dashboard.html"
    legacy = (backend / "pyproject.toml").is_file() and dashboard_path.is_file()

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
            if request.url.path.startswith(("/api/", "/auth/", "/health/")):
                response.headers["Cache-Control"] = "no-store"
            response.headers["X-Correlation-Id"] = cid
            return response
        finally:
            correlation_id_var.reset(token)

    register_exception_handlers(app)

    browser_lib = backend / "node_modules/oidc-client-ts/dist/browser/oidc-client-ts.min.js"

    @app.get("/auth/browser", include_in_schema=False)
    def browser_config() -> dict[str, str]:
        # Next bundles its own OIDC client. A standalone Python deployment
        # does not need the optional HTML dashboard or its browser bundle.
        return settings.browser_config

    @app.get("/auth/client.js", include_in_schema=False)
    def browser_client() -> Response:
        if not legacy or not browser_lib.is_file():
            return Response(status_code=404)
        return FileResponse(browser_lib, media_type="application/javascript")

    @app.get("/analytics", include_in_schema=False)
    def analytics_dashboard() -> Response:
        if not legacy:
            return Response(status_code=404)
        response = FileResponse(dashboard_path)
        response.headers["Referrer-Policy"] = "no-referrer"
        response.headers["Content-Security-Policy"] = "frame-ancestors 'none'; base-uri 'none'; object-src 'none'"
        response.headers["Cache-Control"] = "no-store"
        return response

    app.include_router(health_router)
    app.include_router(v1_router)
    return app


app = create_app()
