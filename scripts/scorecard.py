"""Publish an evidence register derived from the team's existing metric definitions."""
import argparse
import csv
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"
WEB = ROOT / "frontend/app/evidence"
# Role, decision maker, audience in the original KPI register, metric, decision,
# minimum data boundary, negative case, evidence path.
ROLES = [
    ("Candidate", "Candidate", 15, "Choose which missing profile detail to complete.",
     "Own active profile and score version only.",
     "Reject a stale phone edit. A recruiter must never see a private number.", "tests/private_phone.sql"),
    ("Student", "Candidate", 15, "Review personal readiness before sharing a campus application.",
     "Own profile and chosen application. A score never grants consent.",
     "Revoke placement sharing. The employer retains one application and the student retains access.", "tests/campus_sharing.sql"),
    ("Recruiter", "Recruiter", 1, "Decide which stage needs follow-up on an assigned job.",
     "Assigned jobs and visible applications in the chosen submission cohort.",
     "Count repeat events once. After team removal, the same job must disappear.", "tests/assignment_revocation.sql"),
    ("Employer admin", "Company", 4, "Investigate offers that have not turned into joins.",
     "Visible jobs in the job-owning workspace. Exclude unrelated tenants.",
     "A join before an offer cannot count. An outstanding offer stays in the denominator.", "backend/app/api/v1/analytics.py"),
    ("Placement officer", "Placement officer", 4, "Prioritise students with an outstanding offer.",
     "Only active, explicitly shared university applications. Never expose the whole employer pipeline.",
     "Expired or blocked access removes the contribution even when the grant row remains.", "tests/campus_sharing.sql"),
    ("Consultant", "Consultant", 28, "Review sourcing requests before assigning effort.",
     "Own engagements. Access to a profile additionally requires acceptance, permission and no block.",
     "Exclude pending invitations. An accepted engagement alone must never release a blocked profile.", "tests/business_workflow_smoke.sql"),
    ("Gig worker", "Gig worker", 30, "Review accepted applications and protect the next shift.",
     "Own applications and assignments. Keep estimates separate from provider settlements.",
     "Race two overlapping acceptances. Count an accepted then cancelled assignment only once.", "tests/gig_decisions.sql"),
    ("Workspace admin", "Admin", 45, "Reassign unused seats or request capacity.",
     "Active licences and live allocations for this workspace at the same cutoff.",
     "At capacity a second simultaneous allocation must fail. Zero capacity has no utilisation rate.", "tests/licence_boundaries.sql"),
    ("Billing admin", "Billing admin", 39, "Reconcile confirmed recharges before balancing the ledger.",
     "Authorised wallet, currency and settlement period. No cross-currency sum.",
     "Replay a payment reference and its reversal. The retry cannot add value.", "tests/concurrency_and_integrity.sql"),
    ("Platform admin", "Super admin", 47, "Decide whether authentication failures warrant investigation.",
     "Restricted provider aggregates with independent attempt IDs. No passwords or raw tokens.",
     "Successful sessions alone cannot reveal failed attempts. Withhold this rate until outcomes exist.", "docs/security_model.md"),
]

PHASES = [
    (1, 23, "Foundation", "Team", "Design available", "data_dictionary.md",
     "Review candidate ownership, shared keys, duplicate identities and profile field coverage."),
    (24, 35, "Administration, organisations and gigs", "A", "Demo checks passed", "qa_v031.md",
     "Verify competing applicants after commit and external fulfilment in a provider sandbox."),
    (36, 47, "Licences, sourcing and payments", "B", "Partial demo coverage", "qa_v031.md",
     "Verify settled payments, independent webhook replay and sourcing denials."),
    (48, 59, "Notifications, analytics and shared items", "C + team", "Partial", "analytics_showcase.md",
     "Define notification outcomes and event facts. Reconcile the mart and confirm missing Section 8 definitions."),
    (60, 64, "Scale and module fixtures", "Team + A/B/C", "Partial", "team_runbook.md",
     "Validate duplicate and multilingual fixtures, grants and all modules at the approved scale."),
    (65, 69, "Queries and data quality", "Team + A/B/C", "Partial", "../benchmarks/module_evidence.sql",
     "Retain ten plans, outputs and module results. Record data-standard violations separately."),
    (70, 74, "Performance and extrapolation", "Team + A/B/C", "Partial", "benchmark_results.md",
     "Compare equal workloads before and after indexing. Record hardware, row counts, cache effects and extrapolation."),
    (75, 79, "Security and audit", "A/B/C + team", "Local access checks passed", "qa_v031.md",
     "Test real identities against the same records after revocation. Verify sensitive-action audit coverage."),
    (80, 82, "Recovery and acceptance", "Team", "Sign-off pending", "database_handoff.md",
     "Time a fresh restore, compare counts, permissions and checksums, confirm RTO and obtain independent approval."),
]


def compare_catalog(metrics, catalog):
    """The demo can use a declared proxy but must agree on scope and readiness."""
    changes = []
    if len(metrics) != len(catalog):
        raise ValueError("Metric count differs between the planning register and the explorer")
    for target, sample in zip(metrics, catalog, strict=True):
        if (sample["id"] != int(target["id"])
                or sample["roles"] != target["roles"].split("; ")
                or any(sample[k] != target[k] for k in
                       ("section", "group", "priority", "state", "source", "rule"))):
            raise ValueError(f"Review the scope or source of metric {target['id']}")
        if any(sample[k] != target[k] for k in ("name", "formula")):
            changes.append((target, sample))
    return changes


def build():
    with (DOCS / "presentation/kpi_register.csv").open(encoding="utf-8-sig", newline="") as src:
        metrics = list(csv.DictReader(src))
    if [int(m["id"]) for m in metrics] != list(range(1, 51)):
        raise ValueError("KPI register must contain IDs 1 through 50 in order")
    people = []
    for role, audience, number, action, boundary, test, artifact in ROLES:
        metric = metrics[number-1]
        if audience not in metric["roles"].split("; ") or not (ROOT / artifact).is_file():
            raise ValueError(f"Review role evidence for {role}")
        people.append(dict(role=role, metric=number, action=action, boundary=boundary, test=test))
    public = [{k: m[k] for k in ("id","name","group","state","formula","rule","priority","section")}
              for m in metrics]
    return dict(people=people, metrics=public)


def stakeholder_guide(data):
    lines = [
        "# Who decides what in Talentra",
        "",
        "Start with the person affected by a decision. A dashboard audience is never an access grant. These are proposed responsibilities for team review.",
        "",
        "## Identify stakeholders in five steps",
        "",
        "Use the [DDD stakeholder register](ddd/stakeholder_register.csv) to record a stable",
        "stakeholder ID, decision, minimum data, success measure, denied case, and approval",
        "state for each role.",
        "",
        "1. **Trace one record.** Start with the person who creates it, the person it describes and the workspace accountable for it. A candidate owns a profile. An employer owns the application to its job. A university receives revocable visibility.",
        "2. **Identify the decision.** Ask who can act, who could be harmed, who supplies evidence and who can veto release. A provider owns fulfilment outcomes. A gig requester chooses the worker. Finance reconciles settled value.",
        "3. **Specify the least information needed.** Record the actor, workspace, purpose, time window, permitted fields, expiry and revocation conditions. Deny unknown identities and unassigned jobs. Record the negative case before coding.",
        "4. **Choose a measure and countermeasure.** Fix the counting unit, cohort, cutoff, time zone and exclusions. Pair faster hiring with block and revocation checks. Pair gig acceptance with cancellations and overlap failures. Pair recharge value with reversals.",
        "5. **Confirm and revisit.** Have the business owner review one allowed case and one denied case. Engineering links the test and release revision. Operations records the outcome and review date. Reopen the decision if permissions, definitions or the source change.",
        "",
        "## Decision owners",
        "",
        "Metric numbers refer to the [planning register](presentation/kpi_register.csv). A referenced script is a review starting point. A reviewer still needs dated results for the scenario.",
        "",
        "| Stakeholder | Decision and measure | Minimum access | Case to verify | Evidence |",
        "| --- | --- | --- | --- | --- |",
    ]
    for person, row in zip(data["people"], ROLES, strict=True):
        m = data["metrics"][person["metric"]-1]
        lines.append(f"| {person['role']} | {person['action']} #{m['id']} {m['name']} | {person['boundary']} | {person['test']} | [Review](../{row[-1]}) |")
    lines += [
        "",
        "## Stakeholders beyond the ten sign-in views",
        "",
        "| Stakeholder | Responsibility | When to involve them |",
        "| --- | --- | --- |",
        "| Guest or prospective customer | Explore only public synthetic reports | Verify a public build cannot retrieve private API data before each demo |",
        "| Gig requester and external fulfilment provider | Requester approves capacity. Provider supplies authoritative outcomes and earnings | Reconcile dispatch, cancellation pending, replay and delayed outcomes before settlement |",
        "| Identity and payment providers | Supply independent login outcomes and final payment references | Review missing outcomes, duplicates and reversals before using rates |",
        "| Product and hiring leads | Approve event definitions, maturity windows and reapplication policy | Before each metric or eligibility rule becomes a decision criterion |",
        "| Privacy and security reviewer | Review consent, PII, denial cases, access duration and audit completeness | May stop release on any unauthorised access |",
        "| Database operator and independent teammate | Approve the target, run tests, restore into a clean destination and verify roles | Before migrations, handoff and recovery sign-off |",
        "| Organisers and jury | Confirm missing KPI, performance and recovery criteria and inspect evidence | Confirm target definitions before judging compliance |",
        "",
        "## Handoff example",
        "",
        "A placement officer reports fewer applications after a grant expires. The student confirms revocation. The officer checks only the permitted aggregate. An assigned employer recruiter verifies that one canonical application remains. The privacy reviewer checks denial and audit evidence. The database operator investigates only if ownership changed or access persisted. Do not copy contact details into the issue.",
        "",
        "Review the [release scorecard](scorecard.md) before assigning the next change.",
    ]
    return "\n".join(lines)+"\n"


def browser_evidence(report):
    """Only the intended public fields and exact reviewed cases can reach the site."""
    from datetime import datetime, timedelta
    if set(report) != {"checked_at", "schema", "scenarios"} or report["schema"] != "V031":
        raise ValueError("Unexpected browser report")
    stamp = datetime.fromisoformat(report["checked_at"])
    if stamp.utcoffset() != timedelta(0) or stamp.isoformat(timespec="seconds") != report["checked_at"]:
        raise ValueError("Browser report must use UTC")
    invitations = {"Candidate", "Billing admin", "Gig worker"}
    expected = {role: (200, "invitation" if role in invitations else "home") for role, *_ in ROLES}
    for denial in ["Candidate opening recruiter analytics", "Recruiter switching to another tenant",
                   "Recruiter opening billing"]:
        expected[denial] = (403, "invitation")
    for item in report["scenarios"]:
        if (set(item) != {"scenario", "status", "entry"} or
                expected.pop(item["scenario"], None) != (item["status"], item["entry"])):
            raise ValueError("Unreviewed browser result")
    if expected:
        raise ValueError("Missing browser scenarios")
    return stamp.strftime("%d %b %Y at %H:%M UTC")


def archive_evidence(release, archive):
    from collections import Counter
    monthly, expected = Counter(), Counter()
    for day, source, status, count in release["cells"]:
        expected[day[:7], source, status] += count
    jobs = {tuple(row[:3]): row[3] for row in archive["jobs"]}
    if (archive["at"] != release["at"] or archive["checkedCells"] != len(release["cells"])
            or len(jobs) != len(archive["jobs"]) or sum(jobs.values()) != release["jobs"]
            or any(type(n) is not int or n <= 0 for n in jobs.values())):
        raise ValueError("Archive and benchmark captures differ")
    seen = set()
    for month, family, staffing, employment, source, status, count in archive["rows"]:
        key = month, family, staffing, employment, source, status
        if (key in seen or (family, staffing, employment) not in jobs
                or type(count) is not int or count <= 0):
            raise ValueError("Invalid category aggregate")
        seen.add(key)
        monthly[month, source, status] += count
    if monthly != expected:
        raise ValueError("Category source and status counts differ from benchmark")
    handoff = json.loads((WEB / "handoff.json").read_bytes())
    fields = {"bytes", "tables", "rls", "forced", "profiles", "jobs", "applications", "grants", "checkedCells"}
    if (set(handoff) != fields | {"captured", "version", "checkout"}
            or any(type(handoff[k]) is not int or handoff[k] < 0 for k in fields)
            or handoff["captured"] != release["at"]
            or handoff["checkout"] != json.loads((WEB.parent / "studio/map.json").read_bytes())["version"]
            or any(handoff[k] != archive[k] for k in ("version", "tables", "checkedCells"))
            or handoff["profiles"] != release["audit"]["profiles"]
            or handoff["jobs"] != release["jobs"] or handoff["applications"] != release["total"]
            or not handoff["bytes"] or not handoff["forced"] <= handoff["rls"] <= handoff["tables"]
            or handoff["grants"] > 1000):
        raise ValueError("Review the offline handoff evidence and schema version")
    return (f"**[Offline archive check](database_handoff.md#offline-category-check) · {archive['version']}.** "
            f"All {archive['checkedCells']:,} daily source and status counts matched. "
            f"The dump contained {archive['tables']} table data blocks. "
            "The [category extract](../frontend/app/studio/archive.json) reconciles by month, source and status. "
            f"The [handoff inspection](../frontend/app/evidence/handoff.json) verified the first "
            f"{handoff['applications']:,} consecutive application IDs and their expected job, profile and tenant. "
            f"{handoff['rls']} tables had RLS enabled and {handoff['forced']} had forced RLS. "
            f"The archive contains {handoff['grants']:,} of 1,000 expected placement grants. "
            "Restore time and restored permissions remain unverified.")


def scorecard(data):
    browser_at = browser_evidence(json.loads((WEB / "browser-qa.json").read_text(encoding="utf8")))
    sectors = json.loads((ROOT / "frontend/app/market.json").read_text(encoding="utf8"))
    if len(sectors) != 8 or any(len(row) != 13 or any(type(n) is not int or n <= 0 for n in row)
                                for row in sectors.values()):
        raise ValueError("Review market coverage before publishing")
    trends = json.loads((ROOT / "frontend/app/industry-trends.json").read_text(encoding="utf8"))
    if (len(trends) != 52 or any(sum(row["page"] == p for row in trends.values()) != count
                                 for p, count in ((8, 28), (9, 24)))
            or any(len(row["values"]) != 13 or any(type(n) is not int or n <= 0 for n in row["values"])
                   for row in trends.values())
            or any(trends.get(k, {}).get("values") != values for k, values in sectors.items())):
        raise ValueError("Review industry trends and featured monthly observations")
    periods = json.loads((ROOT / "frontend/app/industry-periods.json").read_text(encoding="utf8"))
    if periods.keys() != sectors.keys() or any(
        not pair["prior"] > 0 or pair["current"] != sum(sectors[k][-2:]) / 2
        for k, pair in periods.items()
    ):
        raise ValueError("Review industry comparison periods before publishing")
    locations = json.loads((ROOT / "frontend/app/cities.json").read_text(encoding="utf8"))
    if len(locations) != 63 or any(
        row["page"] not in (10, 11) or not row["region"]
        or any(type(row[k]) is not int or row[k] <= 0 for k in ("prior", "current"))
        or row["prior"] == row["current"] for row in locations.values()
    ):
        raise ValueError("Review location coverage and changes before publishing")
    gains = sum(row["current"] > row["prior"] for row in locations.values())
    from collections import Counter
    from datetime import datetime
    from math import isfinite

    release = json.loads((ROOT / "frontend/app/benchmark/results.json").read_text(encoding="utf8"))
    archive = json.loads((ROOT / "frontend/app/studio/archive.json").read_bytes())
    model = json.loads((ROOT / "frontend/app/studio/map.json").read_text(encoding="utf8"))
    statuses = Counter()
    for _, _, status, count in release["cells"]:
        if type(count) is not int or count < 0:
            raise ValueError("Invalid benchmark cell")
        statuses[status] += count
    n, audit = release["total"], release["audit"]
    if n != sum(statuses.values()) or not 0 <= audit["applicants"] <= min(audit["profiles"], n):
        raise ValueError("Capture does not reconcile")
    def ratio(a, b):
        if not b:
            return "—"
        return f"{a/b:.2%}"
    engineering = release.get("timings")
    if engineering and engineering["queries"]:
        queries = engineering["queries"]
        if not all(isfinite(q["p95"]) and q["p95"] >= 0 for q in queries):
            raise ValueError("Invalid timing evidence")
        tail = max(queries, key=lambda q: q["p95"])
        performance = (f"Across {len(queries)} saved queries, **{tail['label']}** had the highest p95 "
                       f"at **{tail['p95']/1000:.3f} seconds** from {engineering['runs']} measured runs. "
                       "The tail estimate is close to the slowest observation. Compare plans under the same role and filters before changing an index.")
    else:
        performance = "No measured query distribution accompanies this release."
    states = Counter(m["state"] for m in data["metrics"])
    captured = datetime.fromisoformat(release["at"]).strftime("%d %b %Y at %H:%M UTC")
    lines = [
        "# Talentra release scorecard",
        "",
        f"**Decision — hold production sign-off.** The team can demonstrate the design and the saved synthetic benchmark from {captured}. Authentication, current database permissions and recovery still require independent evidence.",
        "",
        "[Stakeholder guide](stakeholders.md) · [Captured aggregates](../frontend/app/benchmark/results.json) · [Planning register](presentation/kpi_register.csv) · [Verification procedure](gate_review.md)",
        "",
        "[Lifecycle plan](lifecycle_plan.md) · [Historical QA assessment](qa_evidence.md)",
        "",
        "**Eight-phase DDD review** · See the [phase-gate scorecard](ddd/gate_scorecard.md),",
        "[requirement docket](ddd/talentra-requirements.json), [stakeholder register](ddd/stakeholder_register.csv),",
        "[competitor coverage](ddd/competitor_coverage.csv), and [NFR register](ddd/nfr_register.csv).",
        "These are evidence-based working artifacts, not independent jury sign-off.",
        "",
        "**28 Dec 2026 · [Isolated V031 verification](qa_v031.md).** All 31 migrations applied and replayed cleanly. The demo passed 14 SQL scripts and seven two-session rollback cases. A restricted API login using locally signed test identities lost recruiter access on the first request after role revocation. The scale figures below come from a separate capture.",
        "",
        f"**[Browser access test](../frontend/app/evidence/browser-qa.json) · {browser_at}.** Ten role views opened and three unauthorized requests returned 403 through Next.js, FastAPI and PostgreSQL. Eight demo accounts used a simulated identity provider. External sign-in remains open.",
        "",
        archive_evidence(release, archive),
        "",
        "## Public market indicators",
        "",
        "The [industry comparison](../frontend/app/industry-trends.json) covers 52 industries and 676 monthly observations from [JobSpeak pages 8 and 9](https://www.infoedge.in/pdfs/News_Events_pdfs/Naukri-Jobspeak-November-2026.pdf#page=8). Each line shows percentage change from its own starting index. The gap compares unrounded changes in percentage points. [Compare software and hardware](https://talentraanalytics.vercel.app/?compare=Software&compare=Hardware&asOf=Nov+2026&from=Oct+2026#trends) and export the selected months with source links. The index measures hiring activity and cannot establish application volume or headcount.",
        "",
        "The [homepage extract](../frontend/app/market.json) contains monthly index points from [Naukri JobSpeak, November 2026, page 8](https://www.infoedge.in/pdfs/News_Events_pdfs/Naukri-Jobspeak-November-2026.pdf#page=8). Compare each industry with itself. The publisher's combined October–November headline has a different denominator.",
        "",
        "The [combined columns](../frontend/app/industry-periods.json) use the published two-month levels for both years. Compare 2026 to 2025 within each window. A change in direction is a reason to inspect the monthly history before making a hiring decision.",
        "",
        "| Industry | Nov 2025 | Nov 2026 | Nov change | Oct–Nov 2025 | Oct–Nov 2026 | Oct–Nov change |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: |",
        *(f"| {key} | {row[0]:,} | {row[-1]:,} | {row[-1]/row[0]-1:+.1%} | "
          f"{periods[key]['prior']:,} | {periods[key]['current']:,} | "
          f"{periods[key]['current']/periods[key]['prior']-1:+.1%} |"
          for key, row in sorted(sectors.items(), key=lambda item: item[1][-1]/item[1][0], reverse=True)),
        "",
        f"Across [the {len(locations)} location pairs](../frontend/app/cities.json), hiring activity rose in {gains} and fell in {len(locations)-gains} from October–November 2025 to October–November 2026. Each location counts once. The [city tables on pages 10–11](https://www.infoedge.in/pdfs/News_Events_pdfs/Naukri-Jobspeak-November-2026.pdf#page=10) include a separate November column that the comparison excludes. These index changes cannot establish a national hiring rate or a count of Talentra applications.",
        "",
        "## Workspace deployment · 29 December",
        "",
        "The [offline release check](../scripts/verify_release.py) installed the Python API wheel outside the checkout. The connected Next.js build returned matching browser settings and four anonymous denials through the API. Readiness correctly returned 503 with PostgreSQL disconnected. The [staging check](vercel_deployment.md#workspace-checks), external sign-in and tenant access review remain open.",
        "",
        "## Posting capacity · 29 December",
        "",
        "The [Top jobs view](backend_integration.md#posting-capacity) compares recorded positions with current visible joins. [Four inline scopes](../backend/tests/open-jobs-sql.cjs) cover assignment, tenant separation, ties and empty results. [Calculation tests](../frontend/job-capacity.test.mjs) keep excess joins separate from gaps. KPI 03, the historical fill rate, still lacks an original opening record per position. Confirm current role access and performance independently.",
        "",
        "## Demand exports · 29 December",
        "",
        "The [category tests](../frontend/category-series.test.mjs) cover calendar gaps, empty baselines, reassigned categories, future months and timestamp precision. The [browser fixture](../backend/tests/hiring.cjs) checks a filtered CSV and cancels output on changed counts, denied printing and a wrong role. These checks use simulated grants. [Fresh PostgreSQL reconciliation](backend_integration.md#job-category-reports) and a timed staging run remain open.",
        "",
        "## Hiring role checks",
        "",
        "The [selection query](../backend/tests/open-jobs-sql.cjs) passed 48 combinations of role requests and simulated grant flags. A recruiter view excludes workspace-wide affiliation measures. Repeat the [two-session check](team_access.md#check-a-shared-hiring-report) with current PostgreSQL grants and an external identity provider before accepting AC-004.",
        "",
        "The [hiring overview](backend_integration.md#hiring-overview-and-monthly-activity) now issues two report statements for a recruiter and three for an administrator, including role selection. Five inline scopes cover tenant and job assignment filters, status history, job capacity and empty results. [Monthly activity tests](../frontend/monthly-outcomes.test.mjs) check the weighted joined share and empty periods. Restricted-role response time and temporary disk usage still need measurement.",
        "",
        "## Open job age · KPI 11",
        "",
        "The [Demand report](backend_integration.md#open-job-age) counts eligible open jobs older than 30 days. The [inline SQL checks](../backend/tests/open-jobs-sql.cjs) cover five scopes. The public illustration matches the daily closing inventory across 365 simulated snapshots. Runtime permissions and scale remain unverified for this measure.",
        "",
        "## Synthetic PostgreSQL benchmark",
        "",
        "| Measure | Observed | Reference | Interpretation |",
        "| --- | ---: | ---: | --- |",
    ]
    for title, value, target in [("Profiles",audit["profiles"],1000000),("Jobs",release["jobs"],100000),("Applications",n,5000000)]:
        lines.append(f"| {title} | {value:,} | {target:,} | {ratio(value,target)} of the B60–B61 volume target |")
    for title, value, explanation in [
        ("Currently joined",statuses["joined"],"Current application status only"),
        ("Currently applied",statuses["applied"],"Age and response time need timestamps"),
        ("Currently rejected",statuses["rejected"],"Includes undecided applications in denominator")]:
        lines.append(f"| {title} | {value:,} | {n:,} | {ratio(value,n)} · {explanation} |")
    for label, key, reason in [
        ("Invalid links", "broken", "Candidate or tenant mismatch"),
        ("Missing history", "missing", "No status event at all"),
        ("Unassigned jobs", "unassigned", "No active team member")]:
        lines.append(f"| {label} | {audit[key]:,} | 0 | {reason} |")
    lines += [
        "",
        f"The audit counts {audit['applicants']:,} distinct applicants. Application counts can exceed people. A zero defect count covers the named check only. Status totals reconcile to {n:,}. Repeated or skipped stages require ordered events. A missing denominator produces an unavailable rate.",
        "",
        performance,
        "",
        f"**Design inventory through {model['version']}.** {len(model['tables'])-len(model['views'])} tables including the migration ledger, {len(model['views'])} views, {len(model['links'])} foreign keys and {len(model['rls'])} tables declaring row security. These counts come from the [migration map](../frontend/app/studio/map.json). Verify the deployed catalog separately.",
        "",
        "## Hiring decisions to verify",
        "",
        "Use [Progression](backend_integration.md#hiring-progression) on the signed-in site. The [embedded SQL cases](../backend/tests/progression-sql.cjs) provide repeatable checks. Confirm the same behavior under real workspace permissions before sign-off.",
        "",
        "| Owner and measure | Check | Decision if the check fails |",
        "| --- | --- | --- |",
        "| Recruiter · conversions #1, #4, #6 | A reversed pair does not convert. A later valid pair counts once. | Review event order and skipped stages before comparing teams. |",
        "| Hiring lead · first join per posting #2 | Start at publication. Include jobs old enough for each deadline. Keep the median over observed first joins separate. | Inspect publication dates, event coverage and recent postings. Do not infer that every opening was filled. |",
        "| Hiring lead · first change #9 | Changed + waiting + unknown equals submissions. Exactly 168 hours stays outside the overdue count. | Investigate missing events and aging applications before claiming faster review. |",
        "| Employer · applications per posting #10 | Count postings with zero responses. Exclude submissions before publication. | Check publication dates and reposts before changing sourcing spend. |",
        "",
        "## Docket evidence by delivery phase",
        "",
        "The supplied [docket](reference/Talentra-Database-Design-Hackathon-Docket.pdf) covers five phases on pages 7–11. Each range below identifies work and evidence to review. The labels are internal assessments. They award no jury points. The provided copy references Sections 8 and 10 without their full targets.",
        "",
        "| Backlog | Work | Owner | Current evidence | Next acceptance step |",
        "| --- | --- | --- | --- | --- |",
    ]
    for start,end,title,owner,state,link,action in PHASES:
        if not (DOCS/link).is_file():
            raise ValueError(link)
        lines.append(f"| B{start}–B{end} | {title} | {owner} | [{state}]({link}) | {action} |")
    if [n for a,b,*_ in PHASES for n in range(a,b+1)] != list(range(1,83)):
        raise ValueError("Incomplete docket mapping")
    lines += [
        "",
        "## How to choose the next change",
        "",
        "1. **Identify the decision and owner.** Record the affected person and the minimum permitted scope in the stakeholder guide.",
        "2. **Specify the metric before coding.** Define a unit, numerator, denominator, exclusions, UTC cutoff, source and comparison period. Reject unknown data instead of silently counting it as zero.",
        "3. **Record a baseline and hypothesis.** For recruiter counts, first verify representative results and assigned access. The working hypothesis is that avoidable scans increase latency. Inspect the plan before proposing a fix.",
        "4. **Run the controlled comparison.** Hold role, filters, snapshot, hardware and warm-up policy constant. Record result equality, p50, p95, p99, buffers and the cost to writes. Reject performance improvements that change visibility or totals.",
        "5. **Decide and monitor.** Attach commit, capture time, owner, evidence and rollback action to the decision log. Review after a new migration or permissions change. Stop release for a leaked row, broken ownership or failed recovery test.",
        "",
        "## KPI planning inventory",
        "",
        "**Metric 45 · Licence seat usage.** In the [workspace admin sample](https://talentraanalytics.vercel.app/login#join?role=tenant_admin), assign three seats, filter licences needing review and switch to billing. Active allocations rise from 22 to 25 across 30 seats. Four uncovered allocations remain visible. [SQL boundary checks](../backend/tests/collections-sql.cjs) cover period end and seat release. A successor period alone cannot verify a paid renewal or cancellation date.",
        "",
        "**Metrics 37 and 44 · Net collections and refund rate.** Open the [billing sample](https://talentraanalytics.vercel.app/login#join?role=billing_admin) and simulate processing a second partial refund. INR collections fall from 12,250 to 11,750 and the refund rate rises from 2% to 6%. USD stays at 140. These are synthetic all-time totals. The [SQL cases](../backend/tests/collections-sql.cjs) check refund scope. Accounting recognition and provider settlement remain separate.",
        "",
        "**Metric 33 · Gig fill time.** Compare [first acceptance and current roster](backend_integration.md#time-to-fill-a-gig) for single and multi-place requests in the administrator view. The [SQL fixture](../backend/tests/gig-outcomes-sql.cjs) covers replacements and reservation mismatches. Historical first full occupancy remains unknown after turnover.",
        "",
        "**Metrics 31 and 34 · Shift completion and repeat workers.** The [outcome report](backend_integration.md#shift-completion-and-repeat-workers) uses scheduled end time. Review overdue shifts and provider matches alongside completions. Repeat worker counts are restricted to workspace administrators. The [fixture](../backend/tests/gig-outcomes-sql.cjs) checks both scope and arithmetic. Live provider reconciliation remains open.",
        "",
        "**Metric 30 · Gig acceptance.** In the [synthetic worker sample](https://talentraanalytics.vercel.app/login#join?role=gig_worker), confirm a cancellation, apply for both remaining shifts and switch to the employer sample. Expand the records below the schedule to trace the earlier booking that changes the denominator. A cancellation releases capacity and retains the acceptance.",
        "",
        "In a connected workspace, workers can open **My outcomes** and administrators can open **Gig outcomes**. The [SQL checks](../backend/tests/gig-outcomes-sql.cjs) exercise a cancelled assignment, workspace isolation, worker scope, missing assignments and the window boundary. Verify these [two routes](backend_integration.md) with independent signed-in users before release.",
        "",
        f"The presentation register contains {len(data['metrics'])} definitions. Its initial labels are {states['Model']} modelled, {states['Partial']} partial and {states['Gap']} gaps. They describe planning coverage, not production tests. Select a stakeholder in the website’s PostgreSQL scorecard to inspect a decision, denominator and failure case.",
        "",
        "| Perspective | Modelled | Partial | Gap | Total |",
        "| --- | ---: | ---: | ---: | ---: |",
    ]
    for group in sorted({m["group"] for m in data["metrics"]}):
        counts=Counter(m["state"] for m in data["metrics"] if m["group"]==group)
        lines.append(f"| {group} | {counts['Model']} | {counts['Partial']} | {counts['Gap']} | {sum(counts.values())} |")
    with (DOCS / "presentation/kpi_register.csv").open(encoding="utf-8-sig", newline="") as src:
        differences = compare_catalog(list(csv.DictReader(src)), json.loads(
            (WEB.parent / "insights/catalog.json").read_bytes()))
    lines.extend(["", "## What the public explorer measures", "",
        f"The [simulation](../frontend/app/insights/catalog.json) differs from the planning register in name or formula for {len(differences)} of 50 metrics. Review these differences with the decision owner before interpreting the sample as a product specification. Matching labels alone cannot verify a calculation.",
        "", "| KPI | Planning definition | Public example |",
        "| --- | --- | --- |"])
    for target, sample in differences:
        lines.append(f"| [{target['id']}](https://talentraanalytics.vercel.app/insights?metric={target['id']}) "
                     f"| {target['name']} · {target['formula']} | {sample['name']} · {sample['formula']} |")
    lines.extend(["", "## Release record", "",
        "Record one line per decision with the UTC date, named reviewer, revision, target environment, source artifact, outcome and follow-up. Pending evidence stays open until reviewed. Never paste secrets or personal records.",
        "", "| Review | Reviewer | Evidence required | Outcome |", "| --- | --- | --- | --- |",
        "| Schema | Database maintainer | Migrated catalog and runtime policy checks | Local V031 passed. Independent review pending |",
        "| Access | Security reviewer | Allowed and denied role tests with a real identity provider | Pending |",
        "| Recovery | Independent operator | Timed restore, integrity and permissions against agreed targets | Pending |",
        "| Production | Product owner | Accepted business definitions and deployment smoke test | Pending |"])
    return "\n".join(lines)+"\n"


if __name__ == "__main__":
    if __package__:
        from .lifecycle import build_review
    else:
        from lifecycle import build_review

    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    check = parser.parse_args().check
    data = build()
    for path, contents in (
        (WEB / "review.json", json.dumps(build_review(), ensure_ascii=False, indent=2)+"\n"),
        (WEB / "decisions.json", json.dumps(data, ensure_ascii=False, indent=2)+"\n"),
        (DOCS / "stakeholders.md", stakeholder_guide(data)),
        (DOCS / "scorecard.md", scorecard(data)),
    ):
        if check:
            if path.read_text(encoding="utf8") != contents:
                raise SystemExit(f"Stale {path.name}. Run python scripts/scorecard.py")
        else:
            path.write_bytes(contents.encode("utf8"))
        print(path.relative_to(ROOT))
