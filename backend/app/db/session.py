from collections.abc import Generator
from contextlib import contextmanager

from sqlalchemy import Engine
from sqlalchemy.orm import Session, sessionmaker

from app.core.exceptions import ServiceUnavailableError


def create_session_factory(engine: Engine | None) -> sessionmaker[Session] | None:
    if engine is None:
        return None
    return sessionmaker(bind=engine, autoflush=False, autocommit=False, expire_on_commit=False)


@contextmanager
def transaction_scope(session_factory: sessionmaker[Session] | None) -> Generator[Session, None, None]:
    if session_factory is None:
        raise ServiceUnavailableError("Database is not configured")
    session = session_factory()
    try:
        with session.begin():
            yield session
    except Exception:
        session.rollback()
        raise
    finally:
        session.close()
