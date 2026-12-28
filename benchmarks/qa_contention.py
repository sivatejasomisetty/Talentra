"""Two independent sessions exercising existing demo fixtures. Never commit."""
from concurrent.futures import ThreadPoolExecutor
from time import monotonic, sleep

QA = "talentra_restore_qa"
CONTEXT = """SELECT security.set_request_context(
    '00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000102')"""

CASES = {
    "Wallet retry": """SELECT billing.debit_wallet(
        '00000000-0000-4000-8000-000000000901',1,'qa-contended-wallet',repeat('a',64),
        '00000000-0000-4000-8000-000000000004')""",
    "Gig acceptance": """SELECT gig.accept_gig_application(
        '00000000-0000-4000-8000-000000000703','00000000-0000-4000-8000-000000000004')""",
    "Subscription overlap": """INSERT INTO licensing.subscription_period(licence_id,period_start,period_end)
        VALUES ('00000000-0000-4000-8000-000000000801',now()+interval '100 days',
                now()+interval '110 days') RETURNING id""",
    "Device registration": """SELECT licensing.open_user_session(
        '00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000102',
        repeat('d',64)::char(64),'device_type.desktop','Demo','127.0.0.1','QA')""",
}


PHONE = "Concurrent primary phone creation"
PERSONAL = """SELECT security.set_request_context('00000000-0000-4000-8000-000000000007',NULL)"""
ADD_PHONE = """SELECT profile.edit_private_phone('save',NULL,NULL,'IN','+919999000456')='added'"""
GIG = "Gig acceptance vs withdrawal"
WORKER = """SELECT security.set_request_context(
    '00000000-0000-4000-8000-000000000008','00000000-0000-4000-8000-000000000102')"""
WITHDRAW = """SELECT gig.decide_application(
    '00000000-0000-4000-8000-000000000703','withdraw',NULL)"""
CAMPUS = "Placement share vs revoke"
STUDENT = """SELECT security.set_request_context(
    '00000000-0000-4000-8000-000000000007','00000000-0000-4000-8000-000000000101')"""
SHARE = """SELECT campus.share_application('00000000-0000-4000-8000-000000000501',7,grant_id,granted_at)
           FROM campus.student_permissions() WHERE university_id=security.current_tenant_id()"""
REVOKE = """SELECT campus.revoke_placement_access(grant_id,granted_at)
            FROM campus.student_permissions() WHERE university_id=security.current_tenant_id()"""


def begin(c, case, contender=False):
    c.execute("SET TRANSACTION READ WRITE")
    c.execute("SET LOCAL lock_timeout='5s'")
    c.execute("SET LOCAL statement_timeout='8s'")
    identities = {CAMPUS: STUDENT, GIG: WORKER if contender else CONTEXT, PHONE: PERSONAL}
    if case in identities:
        c.execute("SET LOCAL ROLE talentra_app")
    c.execute(identities.get(case, CONTEXT))


def run_pair(first, second, case, *, port=5432):
    if port not in (5432, 55439):
        raise ValueError("Unexpected QA port")
    operations = {**CASES, CAMPUS: SHARE, GIG: CASES["Gig acceptance"], PHONE: ADD_PHONE}
    sql = operations[case]
    retry = {CAMPUS: REVOKE, GIG: WITHDRAW}.get(case, sql)
    for c in (first, second):
        if (c.info.dbname, c.info.host, c.info.port, c.info.user) != (QA, "127.0.0.1", port, "postgres"):
            raise ValueError("Unexpected QA connection")
    pid = second.info.backend_pid
    if pid == first.info.backend_pid:
        raise ValueError("Expected two independent sessions")

    def contender():
        with second.transaction(force_rollback=True):
            begin(second, case, contender=True)
            return second.execute(retry).fetchone()[0]

    with ThreadPoolExecutor(max_workers=1) as pool:
        with first.transaction(force_rollback=True):
            begin(first, case)
            if not first.execute(sql).fetchone()[0]:
                raise ValueError("Missing first operation result")
            waiting = pool.submit(contender)
            deadline = monotonic() + 3
            while not first.execute(
                "SELECT pg_backend_pid() = ANY(pg_blocking_pids(%s::integer))", (pid,)
            ).fetchone()[0]:
                if waiting.done():
                    waiting.result()
                    raise ValueError("Contender finished without waiting")
                if monotonic() >= deadline:
                    raise TimeoutError("No lock dependency observed")
                sleep(0.025)
        if not waiting.result(timeout=10):
            raise ValueError("Contender did not recover after rollback")
