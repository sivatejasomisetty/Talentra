"""Controlled read-only access-path comparisons on the disposable demo fixture."""
from statistics import median

# No user input is interpolated. Predicates use deterministic fixture values or
# self-selected sample keys so an empty module can be identified explicitly.
CASES = {
    "Master": "SELECT id FROM master.skill WHERE skill_code=(SELECT min(skill_code) FROM master.skill)",
    "Profile": "SELECT id FROM profile.candidate_profile WHERE current_country_code='IN'",
    "Applications": """SELECT id FROM recruitment.application WHERE
        job_requirement_id='00000000-0000-4000-8000-000000000401' ORDER BY application_status_key,submitted_at DESC""",
    "Administration": """SELECT id FROM security.audit_event WHERE
        tenant_id='00000000-0000-4000-8000-000000000102' ORDER BY occurred_at DESC LIMIT 20""",
    "Organisation": "SELECT id FROM organisation.organisation WHERE tenant_id='00000000-0000-4000-8000-000000000102'",
    "Gigs": "SELECT id FROM gig.gig_request WHERE request_status_key='gig_request_status.open' ORDER BY start_at LIMIT 20",
    "Licences": "SELECT user_account_id FROM licensing.seat_allocation WHERE released_at IS NULL",
    "Sourcing": """SELECT id FROM sourcing.sourcing_request WHERE
        job_requirement_id='00000000-0000-4000-8000-000000000401'""",
    "Wallet": """SELECT id FROM billing.wallet_ledger_entry WHERE
        wallet_id='00000000-0000-4000-8000-000000000901' ORDER BY created_at DESC LIMIT 20""",
    "Notifications": """SELECT queued_at FROM communication.notification_delivery
        WHERE delivery_status_key='notification_delivery_status.queued' ORDER BY queued_at LIMIT 20""",
    "Analytics": """SELECT job_key FROM analytics.dim_job_version
        WHERE tenant_id='00000000-0000-4000-8000-000000000102' AND observed_until IS NULL""",
}


def indexes(node):
    names = {node["Index Name"]} if "Index Name" in node else set()
    for child in node.get("Plans", []):
        names.update(indexes(child))
    return names


def measure(c, report):
    results = report["trials"] = {}
    for name, statement in CASES.items():
        with c.transaction():
            c.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
            case = results[name] = {}
            # A custom plan per observation prevents reuse across planner configurations.
            for mode in ("scan", "normal"):
                setting = "off" if mode == "scan" else "on"
                for option in ("enable_indexscan", "enable_bitmapscan", "enable_indexonlyscan"):
                    c.execute(f"SET LOCAL {option} = {setting}")
                observations = [c.execute("EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) " + statement,
                                          prepare=False).fetchone()[0][0] for _ in range(6)]
                plan = observations[0]["Plan"]
                case[mode] = {"rows": plan["Actual Rows"], "indexes": sorted(indexes(plan)),
                              "median_ms": median(p["Execution Time"] for p in observations[1:])}
            if case["normal"]["rows"] != case["scan"]["rows"]:
                raise ValueError("Planner row totals disagree")
            case["observed"] = bool(case["normal"]["rows"] and case["normal"]["indexes"]
                                    and not case["scan"]["indexes"])
