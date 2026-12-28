"""Exercise hiring handlers under the restricted role on the disposable demo database."""
from datetime import datetime, timedelta, timezone
from uuid import UUID, uuid4

from sqlalchemy import create_engine, text
from sqlalchemy.exc import DBAPIError
from sqlalchemy.orm import Session
from sqlalchemy.pool import NullPool


def verify_hiring(driver, *, port=5432):
    if port not in (5432, 55439):
        raise ValueError("Unexpected fixture port")
    from app.api.v1 import analytics, hiring, marketplace, operations
    from app.auth.principal import Principal
    from app.core.exceptions import AppError
    from app.db.context import set_request_context

    def checked():
        c = driver()
        if (c.info.host, c.info.port, c.info.dbname, c.info.user) != (
            "127.0.0.1", port, "talentra_restore_qa", "postgres"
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
            screening = session.execute(text(
                "SELECT EXISTS(SELECT FROM public.tal_schema_migration WHERE version='V028')"
            )).scalar_one()
            session.execute(text("SET LOCAL ROLE talentra_app"))
            expect(session.execute(text("""
                SELECT NOT rolsuper AND NOT rolbypassrls AND row_security_active('recruitment.application')
                FROM pg_roles WHERE rolname=current_user
            """)).scalar_one())
            set_request_context(session, demo(7), None)
            if hiring.phone_enabled(session):
                original = hiring.private_phone(session)
                expect(original["available"] and original["phone"] is None)
                phone = hiring.PhoneEdit(action="save", country="IN", number="+919999000456")
                expect(hiring.edit_phone(phone, session)["status"] == "added")
                contact = hiring.private_phone(session)["phone"]
                expect(contact["ending"] == "0456" and contact["private"] and not contact["verified"])
                conflict(lambda: hiring.edit_phone(phone, session))
                remove = hiring.PhoneEdit(action="remove", contact_id=contact["contact_id"],
                                          row_version=contact["row_version"])
                set_request_context(session, demo(5), demo(102))
                conflict(lambda: hiring.edit_phone(remove, session))
                set_request_context(session, demo(7), None)
                expect(hiring.edit_phone(remove, session)["status"] == "removed")
                expect(hiring.private_phone(session)["phone"] is None)
            set_request_context(session, demo(4), demo(102))
            admin = Principal("fixture", "admin", internal_user_id=demo(4))
            baseline = analytics.progression(90, session, admin, demo(102), role="employer_admin")
            expect(baseline["report_role"] == "employer_admin")
            # This admin also holds a tenant grant, but has no recruiter grant.
            try:
                analytics.progression(90, session, admin, demo(102), role="recruiter")
            except AppError as exc:
                expect(exc.status_code == 403)
            else:
                raise ValueError("An unrelated grant opened recruiter progression")

            def employer_age():
                report = analytics.get_analytics_overview(session, admin, demo(102), role="employer_admin")
                expect(report["report_role"] == "employer_admin")
                return report["open_job_age"]

            age_before = employer_age()
            report = operations.billing(session)
            expect(any(w["currency_code"] == "INR" and w["reconciled"] for w in report["wallets"]))
            expect(any(l["id"] == demo(801) for l in report["licences"]))
            member = next(m for m in hiring.team(session) if m["recruiter_reference"] == "000000000005")
            key = uuid4()
            body = hiring.Vacancy(posting_id=key, membership_id=member["membership_id"],
                title="QA workflow", description="Temporary application lifecycle check.",
                city="Bengaluru", positions=1, days=10, category="permanent",
                employment="permanent", arrangement="hybrid")
            if screening:
                body = body.model_copy(update={"questions": [
                    hiring.ScreeningQuestion(prompt="Experience", type="text", required=True),
                    hiring.ScreeningQuestion(prompt="Remote", type="boolean", required=True),
                    hiring.ScreeningQuestion(prompt="Shift", type="single_choice", required=True,
                                             options=["Day", "Night"]),
                    hiring.ScreeningQuestion(prompt="Tools", type="multiple_choice", required=True,
                                             options=["SQL", "Python"]),
                ]})
            expect(hiring.publish(body, session)["id"] == key)
            conflict(lambda: hiring.publish(body, session))
            young = employer_age()["bands"][0]
            expect(young["jobs"] == age_before["bands"][0]["jobs"] + 1)
            expect(young["without_applications"] ==
                   age_before["bands"][0]["without_applications"] + 1)

            set_request_context(session, demo(7), demo(102))
            detail = hiring.detail(key, session)
            expect(not detail["applied"])
            submission = hiring.JobSubmission()
            if screening:
                questions = detail["forms"][0]["questions"]
                expect([q["prompt"] for q in questions] == ["Experience", "Remote", "Shift", "Tools"])
                try:
                    with session.begin_nested():
                        hiring.apply(key, submission, session)
                except AppError as exc:
                    expect(exc.status_code == 422)
                else:
                    raise ValueError("Incomplete application accepted")
                # Same candidate and employer, different job. The additional
                # policy must reject an otherwise valid question ID.
                try:
                    with session.begin_nested():
                        session.execute(text("""
                            INSERT INTO recruitment.application_answer(application_id,question_id,answer_text)
                            VALUES (:app,:question,'Wrong job')
                        """), {"app": demo(501), "question": questions[0]["id"]})
                except DBAPIError as exc:
                    expect(exc.orig.sqlstate == "42501")
                else:
                    raise ValueError("Mismatched question accepted")
                submission = hiring.JobSubmission(cover_note="Demo cover note", answers=[
                    hiring.Answer(question_id=questions[0]["id"], value="Data operations"),
                    hiring.Answer(question_id=questions[1]["id"], value="false"),
                    hiring.Answer(question_id=questions[2]["id"], options=[questions[2]["options"][1]["id"]]),
                    hiring.Answer(question_id=questions[3]["id"], options=[o["id"] for o in questions[3]["options"]]),
                ])
            app = hiring.apply(key, submission, session)
            conflict(lambda: hiring.apply(key, hiring.JobSubmission(), session))
            expect(any(r["id"] == app["id"] for r in hiring.my_applications(0, session)))
            def denied_pipeline():
                try:
                    hiring.pipeline(key, 0, "all", session)
                except AppError as exc:
                    expect(exc.status_code == 404)
                else:
                    raise ValueError("Unassigned actor received recruiter totals")

            expect(not hiring.queue(key, 0, session))
            denied_pipeline()
            if screening:
                current = hiring.Version(row_version=app["row_version"])
                conflict(lambda: hiring.review(key, app["id"], current, session))

            set_request_context(session, demo(5), demo(102))
            expect(hiring.queue(key, 0, session)[0]["id"] == app["id"])
            pipeline = hiring.pipeline(key, 0, "aged", session)
            expect(pipeline["counts"] == {"applied": 1} and pipeline["aged"] == 0 and not pipeline["items"])
            if screening:
                conflict(lambda: hiring.review(demo(401), app["id"], current, session))
                result = hiring.review(key, app["id"], current, session)
                expect(result["cover_note"] == "Demo cover note")
                expect([r["value"] or r["options"] for r in result["answers"]]
                       == ["Data operations", "false", ["Night"], ["SQL", "Python"]])
            version = app["row_version"]
            for stage in ("screening", "shortlisted", "interview", "offered", "joined"):
                decision = hiring.Decision(stage=stage, row_version=version)
                result = hiring.decide(key, app["id"], decision, session)
                expect(result["stage"] == stage and result["row_version"] == version + 1)
                version += 1
                pipeline = hiring.pipeline(key, 0, stage, session)
                expect(pipeline["counts"] == {stage: 1} and pipeline["total"] == 1)
                expect(pipeline["items"][0]["id"] == str(app["id"]))
                if stage == "screening":
                    stale = hiring.Decision(stage="shortlisted", row_version=version-1)
                    conflict(lambda: hiring.decide(key, app["id"], stale, session))

            set_request_context(session, demo(4), demo(102))
            log = [r for r in hiring.activity(session) if r["resource_id"] in (key, app["id"])]
            expect(len(log) == (9 if screening else 8))
            events = session.execute(text("""
                SELECT count(*) FROM recruitment.application_status_event WHERE application_id=:id
            """), {"id": app["id"]}).scalar_one()
            expect(events == 6)
            # Filling this one-position posting removes it from open inventory.
            expect(employer_age() == {**age_before, "at_capacity": age_before["at_capacity"] + 1})
            progression = analytics.progression(90, session, admin, demo(102), role="employer_admin")
            expect(progression["submitted"] == baseline["submitted"] + 1)
            expect(progression["missing"] == baseline["missing"])
            expect(progression["response"]["changed"] == baseline["response"]["changed"] + 1)
            expect(progression["response"]["waiting"] == baseline["response"]["waiting"])
            # This job reached joined in the same database transaction as publication.
            # It contributes to observed times but is too new for any deadline.
            speed = progression["speed"]
            expect(speed["joined_jobs"] == baseline["speed"]["joined_jobs"] + 1)
            expect(speed["milestones"] == baseline["speed"]["milestones"])
            expect(speed["median_application_hours"] >= 0 and speed["median_join_hours"] >= 0)
            if not baseline["speed"]["joined_jobs"]:
                expect(speed["median_join_hours"] == 0)
            for field in ("posted_jobs", "post_applications", "jobs_with_applications"):
                expect(progression["postings"][field] == baseline["postings"][field] + 1)
            for metric in ("screen_to_shortlist", "shortlist_to_interview", "interview_to_offer", "offer_to_join"):
                expect(progression[metric] == baseline[metric] + 1)
            for old, new in zip(baseline["stages"], progression["stages"], strict=True):
                expect(new["current"] == old["current"] + int(new["key"] == "joined"))
                expect(new["reached"] == old["reached"] + int(new["key"] not in ("withdrawn", "rejected")))

            if screening:
                from app.api.v1 import campus

                def answer_count():
                    return session.execute(text("""
                        SELECT count(*) FROM recruitment.application_answer WHERE application_id=:app
                    """), {"app": app["id"]}).scalar_one()

                # The officer can count the shared application without reading its answers.
                guard = session.begin_nested()
                try:
                    set_request_context(session, demo(7), demo(101))
                    link = next(r for r in campus.permissions(session) if r["university_id"] == demo(101))
                    campus.share(app["id"], campus.Share(days=7, grant_id=link["grant_id"],
                                                         granted_at=link["granted_at"]), session)
                    set_request_context(session, demo(3), demo(101))
                    expect(session.execute(text("SELECT EXISTS(SELECT FROM recruitment.application WHERE id=:id)"),
                                           {"id": app["id"]}).scalar_one())
                    expect(answer_count() == 0)
                    set_request_context(session, demo(7), demo(102))
                    expect(answer_count() == 4)
                    session.execute(text("""
                        INSERT INTO profile.blocked_party(candidate_profile_id,blocked_user_account_id,created_by)
                        VALUES(:candidate,:recruiter,security.current_user_id())
                    """), {"candidate": demo(301), "recruiter": demo(5)})
                    set_request_context(session, demo(5), demo(102))
                    hidden = hiring.pipeline(key, 0, "all", session)
                    expect(hidden["total"] == 0 and not hidden["counts"] and not hidden["items"])
                    expect(answer_count() == 0)
                    conflict(lambda: hiring.review(key, app["id"], hiring.Version(row_version=version), session))
                finally:
                    guard.rollback()
                # An assignment change must invalidate the same recruiter's next read.
                guard = session.begin_nested()
                try:
                    set_request_context(session, demo(5), demo(102))
                    expect(answer_count() == 4)
                    conflict(lambda: hiring.review(key, app["id"], current, session))
                    set_request_context(session, demo(4), demo(102))
                    expect(session.execute(text("""
                        UPDATE recruitment.job_team_member
                        SET revoked_by=security.current_user_id(),revoked_at=clock_timestamp()
                        WHERE job_requirement_id=:job AND user_account_id=:recruiter AND revoked_at IS NULL
                        RETURNING id
                    """), {"job": key, "recruiter": demo(5)}).scalar_one())
                    set_request_context(session, demo(5), demo(102))
                    denied_pipeline()
                    expect(answer_count() == 0)
                    conflict(lambda: hiring.review(key, app["id"], hiring.Version(row_version=version), session))
                finally:
                    guard.rollback()
                set_request_context(session, demo(4), demo(102))

            consultant = next(m for m in hiring.consultants(session) if m["reference"] == "000000000006")
            invitation = body.model_copy(update={"posting_id": uuid4(), "title": "QA sourcing", "questions": [],
                                                  "consultant_membership_id": consultant["id"]})
            expect(hiring.publish(invitation, session)["invited"])
            set_request_context(session, demo(6), demo(102))
            brief = next(b for b in marketplace.briefs(0, session) if b["brief"] == "QA sourcing")
            expect(brief["job"] is None and brief["status"] == "invited")
            accept = marketplace.Response(accept=True)
            marketplace.respond(brief["id"], accept, session)
            conflict(lambda: marketplace.respond(brief["id"], accept, session))
            expect(any(b["id"] == brief["id"] and b["job"] == "QA sourcing"
                       for b in marketplace.briefs(0, session)))

            set_request_context(session, demo(4), demo(102))
            start = datetime.now(timezone.utc) + timedelta(days=30)
            shift = marketplace.Gig(posting_id=uuid4(), organisation_id=demo(202), title="QA shift",
                description="Temporary shift for a rollback test", category="design", capacity=1,
                amount="125.40", basis="hourly", currency="INR",
                start_at=start, end_at=start+timedelta(hours=2))
            gig = marketplace.publish(shift, session)["id"]
            conflict(lambda: marketplace.publish(shift, session))
            other = marketplace.publish(shift.model_copy(update={"posting_id":uuid4()}), session)["id"]
            set_request_context(session, demo(8), demo(102))
            expect(any(r["id"] == gig and not r["overlaps"] for r in marketplace.openings(0, session)))
            application = marketplace.apply(gig, hiring.Submission(), session)["id"]
            conflict(lambda: marketplace.apply(gig, hiring.Submission(), session))
            expect(not marketplace.applicants(gig, 0, session))
            set_request_context(session, demo(4), demo(102))
            expect(marketplace.applicants(gig, 0, session)[0]["id"] == application)
            marketplace.accept(gig, application, session)
            conflict(lambda: marketplace.accept(gig, application, session))
            expect(any(r["id"] == gig and r["status"] == "filled" and r["accepted_count"] == 1
                       for r in marketplace.requests(0, session)["requests"]))
            set_request_context(session, demo(8), demo(102))
            expect(any(r["id"] == other and r["overlaps"] for r in marketplace.openings(0, session)))
            conflict(lambda: marketplace.apply(other, hiring.Submission(), session))
            expect(any(r["id"] == application and r["assignment"] == "assigned"
                       for r in marketplace.mine(0, session)))
            if marketplace.has_decisions(session):
                conflict(lambda: marketplace.withdraw(application, session))
                for _ in range(2):
                    expect(marketplace.cancel(application, session)["status"] == "cancelled")
                expect(any(r["id"] == other and not r["overlaps"] for r in marketplace.openings(0, session)))
                retry = marketplace.apply(other, hiring.Submission(), session)["id"]
                expect(marketplace.withdraw(retry, session)["status"] == "withdrawn")
                set_request_context(session, demo(4), demo(102))
                expect(any(r["id"] == gig and r["status"] == "open" and r["accepted_count"] == 0
                           for r in marketplace.requests(0, session)["requests"]))
            session.rollback()
            session.execute(text("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY"))
            session.execute(text("SET LOCAL ROLE talentra_app"))
            set_request_context(session, demo(1), None)
            controls = operations.platform_checks(session)
            expect(all(controls[k] for k in ("restricted", "read_only", "consistent", "ordinary_access")))
            expect(len(controls["tables"]) == 10 and all(
                t["present"] and t["rls_active"] and t["independent_owner"] and t["protected_history"] is not False
                for t in controls["tables"]
            ))
            set_request_context(session, demo(4), demo(102))
            expect(not session.execute(text("SELECT EXISTS(SELECT FROM recruitment.job_requirement WHERE id=:id)"),
                                       {"id": key}).scalar_one())
            expect(not session.execute(text("SELECT EXISTS(SELECT FROM gig.gig_request WHERE id=:id)"),
                                       {"id": gig}).scalar_one())
    finally:
        engine.dispose()
