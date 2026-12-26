"""Exercise real hiring handlers under the restricted role on the V026 demo database."""
from uuid import UUID, uuid4

from sqlalchemy import create_engine, text
from sqlalchemy.orm import Session
from sqlalchemy.pool import NullPool


def verify_hiring(driver):
    from app.api.v1 import hiring
    from app.core.exceptions import AppError
    from app.db.context import set_request_context

    def checked():
        c = driver()
        if (c.info.host, c.info.port, c.info.dbname, c.info.user) != (
            "127.0.0.1", 5432, "talentra_restore_qa", "postgres"
        ):
            c.close()
            raise ValueError("Unexpected fixture database")
        c.autocommit = False
        return c

    def demo(n):
        return UUID(f"00000000-0000-4000-8000-{n:012d}")

    def expect(condition):
        if not condition:
            raise ValueError("Hiring verification failed")

    def conflict(action):
        try:
            action()
        except AppError as exc:
            expect(exc.status_code == 409)
        else:
            raise ValueError("Unexpected successful action")

    engine = create_engine("postgresql+psycopg://", creator=checked,
                           poolclass=NullPool, hide_parameters=True)
    # Session closes without commit. Do not replace this with a committing context.
    try:
        with Session(engine) as session:
            session.execute(text("SET TRANSACTION READ WRITE"))
            session.execute(text("SET LOCAL ROLE talentra_app"))
            expect(session.execute(text("""
                SELECT NOT rolsuper AND NOT rolbypassrls AND row_security_active('recruitment.application')
                FROM pg_roles WHERE rolname=current_user
            """)).scalar_one())
            set_request_context(session, demo(4), demo(102))
            member = next(m for m in hiring.team(session) if m["recruiter_reference"] == "000000000005")
            key = uuid4()
            body = hiring.Vacancy(posting_id=key, membership_id=member["membership_id"],
                title="QA workflow", description="Temporary application lifecycle check.",
                city="Bengaluru", positions=1, days=10, category="permanent",
                employment="permanent", arrangement="hybrid")
            expect(hiring.publish(body, session)["id"] == key)
            conflict(lambda: hiring.publish(body, session))

            set_request_context(session, demo(7), demo(102))
            expect(not hiring.detail(key, session)["applied"])
            app = hiring.apply(key, hiring.Submission(), session)
            conflict(lambda: hiring.apply(key, hiring.Submission(), session))
            expect(any(r["id"] == app["id"] for r in hiring.my_applications(0, session)))
            expect(not hiring.queue(key, 0, session))

            set_request_context(session, demo(5), demo(102))
            expect(hiring.queue(key, 0, session)[0]["id"] == app["id"])
            version = app["row_version"]
            for stage in ("screening", "shortlisted", "interview", "offered", "joined"):
                decision = hiring.Decision(stage=stage, row_version=version)
                result = hiring.decide(key, app["id"], decision, session)
                expect(result["stage"] == stage and result["row_version"] == version + 1)
                version += 1
                if stage == "screening":
                    stale = hiring.Decision(stage="shortlisted", row_version=version-1)
                    conflict(lambda: hiring.decide(key, app["id"], stale, session))

            set_request_context(session, demo(4), demo(102))
            log = [r for r in hiring.activity(session) if r["resource_id"] in (key, app["id"])]
            expect(len(log) == 8)
            events = session.execute(text("""
                SELECT count(*) FROM recruitment.application_status_event WHERE application_id=:id
            """), {"id": app["id"]}).scalar_one()
            expect(events == 6)
            session.rollback()
            session.execute(text("SET LOCAL ROLE talentra_app"))
            set_request_context(session, demo(4), demo(102))
            expect(not session.execute(text("SELECT EXISTS(SELECT FROM recruitment.job_requirement WHERE id=:id)"),
                                       {"id": key}).scalar_one())
    finally:
        engine.dispose()
