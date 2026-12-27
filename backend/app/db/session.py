from collections.abc import Generator
from contextlib import contextmanager

from sqlalchemy import Engine, text
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session, sessionmaker

from app.core.exceptions import ServiceUnavailableError


def create_session_factory(engine: Engine | None) -> sessionmaker[Session] | None:
    if engine is None:
        return None
    return sessionmaker(bind=engine, autoflush=False, autocommit=False, expire_on_commit=False)


# A pooled connection must start clean, with the actual API login. Check before
# resolving any identity. The platform report supplies more detailed diagnostics.
RUNTIME_CHECK = text("""
    SELECT current_user='talentra_app' AND session_user=current_user
      AND NOT r.rolsuper AND NOT r.rolbypassrls AND NOT r.rolcreaterole
      AND NOT r.rolcreatedb AND NOT r.rolreplication
      AND current_setting('row_security')='on'
      AND nullif(current_setting('app.user_id',true),'') IS NULL
      AND nullif(current_setting('app.tenant_id',true),'') IS NULL
      AND nullif(current_setting('app.platform_access_session_id',true),'') IS NULL
      AND NOT EXISTS (
        SELECT 1 FROM pg_catalog.pg_class c
        JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
        WHERE c.relkind IN ('r','p') AND c.relowner=r.oid
          AND n.nspname IN ('identity','tenant','organisation','profile','recruitment',
                            'sourcing','gig','billing','licensing','security','campus',
                            'communication','integration','support','analytics','learning',
                            'community','market','master')
      )
      AND NOT EXISTS (
        SELECT FROM (VALUES
          ('profile.candidate_profile'::regclass,false),('recruitment.job_requirement'::regclass,false),
          ('recruitment.application'::regclass,false),('recruitment.application_status_event'::regclass,true),
          ('sourcing.consultant_engagement'::regclass,false),('gig.gig_assignment'::regclass,false),
          ('billing.wallet'::regclass,false),('billing.wallet_ledger_entry'::regclass,true),
          ('licensing.licence'::regclass,false),('security.audit_event'::regclass,true)
        ) AS protected(relation,history)
        WHERE row_security_active(relation) IS NOT TRUE OR (history AND
          (has_any_column_privilege(relation,'UPDATE') OR has_table_privilege(relation,'DELETE,TRUNCATE')))
      )
    FROM pg_catalog.pg_roles r WHERE r.rolname=current_user
""")


@contextmanager
def transaction_scope(session_factory: sessionmaker[Session] | None, *, read_only: bool = False
                      ) -> Generator[Session, None, None]:
    if session_factory is None:
        raise ServiceUnavailableError("Database is not configured")
    session = session_factory()
    try:
        with session.begin():
            try:
                if read_only:
                    session.execute(text("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY"))
                if session.execute(RUNTIME_CHECK).scalar_one() is not True:
                    raise ServiceUnavailableError("Database runtime checks failed")
            except SQLAlchemyError as exc:
                raise ServiceUnavailableError("Database runtime unavailable") from exc
            yield session
    except Exception:
        session.rollback()
        raise
    finally:
        session.close()
