from sqlalchemy import Engine, create_engine

from app.core.config import Settings


def normalize_sqlalchemy_url(database_url: str) -> str:
    if database_url.startswith("postgresql://"):
        return database_url.replace("postgresql://", "postgresql+psycopg://", 1)
    return database_url


def create_db_engine(settings: Settings) -> Engine | None:
    if not settings.database_url:
        return None
    url = normalize_sqlalchemy_url(settings.database_url)
    return create_engine(
        url,
        pool_size=settings.db_pool_size,
        max_overflow=settings.db_max_overflow,
        pool_timeout=settings.db_pool_timeout,
        pool_recycle=settings.db_pool_recycle,
        pool_pre_ping=True,
        hide_parameters=True,
        # Disable server-side prepared statements for Neon PgBouncer transaction pooling.
        connect_args={"prepare_threshold": None},
    )
