#!/usr/bin/env python3
"""Generate Talentra Markdown and Interactive HTML Data Dictionaries.

Parses the ordered repository migrations and migration runner offline.
Outputs:
  - docs/data_dictionary.md
  - docs/data_dictionary.html
"""

from __future__ import annotations

import argparse
import html
import hashlib
import json
import re
from collections import defaultdict
from pathlib import Path
from typing import Any

from schema_catalog import build_metadata

ROOT = Path(__file__).resolve().parent.parent
OUT_MD = ROOT / "docs" / "data_dictionary.md"
OUT_HTML = ROOT / "docs" / "data_dictionary.html"

SCHEMA_DESCRIPTIONS: dict[str, str] = {
    "master": "Global reference catalogs: lookup values, translations, currencies, countries, and canonical skills.",
    "identity": "Global person/user accounts and external OIDC/IdP authentication subject mappings.",
    "security": "Platform-wide role definitions, break-glass admin grants, immutable audit trail, and error logs.",
    "tenant": "Multi-tenant workspaces (employer, university, agency, platform) and user memberships/roles.",
    "organisation": "Legal entities, locations, identifiers, and sub-organisation memberships within a tenant.",
    "profile": "Person-owned canonical candidate profile, contacts, education, experience, skills, visibility grants, and org blocks.",
    "recruitment": "Tenant-owned job requisitions, screening questionnaires, canonical applications, recruiter team assignments, and university visibility grants.",
    "sourcing": "External/agency consultant sourcing engagements and candidate submissions.",
    "gig": "Separate gig marketplace: worker profiles, availability slots, service offerings, requests, applications, and conflict-free assignments.",
    "billing": "Commercial wallet ledgers (append-only), idempotent transactions, invoices, payments, and subscriptions.",
    "licensing": "Tenant feature entitlements, seat allocations, and registered device limits.",
    "communication": "Notification templates, user preferences, outbox messages, and delivery tracking.",
    "integration": "External webhook endpoints, inbound/outbound sync jobs, and API integration logs.",
    "analytics": "Reporting views and the restricted application mart, including its job versions and refresh ledger.",
    "campus": "University departments, programmes, cohorts, placement drives and candidate eligibility decisions.",
    "market": "Salary percentiles, company ratings and demand trends at the recorded observation grain.",
    "support": "Customer support tickets, messages, and escalation metadata.",
    "community": "Community forums, posts, reactions, and peer engagement.",
    "learning": "Learning courses, enrollments, assessments, and micro-credentials.",
    "public": "Migration ledger (tal_schema_migration) tracking applied immutable SQL versions and SHA-256 checksums.",
}

SCHEMA_ORDER = [
    "master",
    "identity",
    "security",
    "tenant",
    "organisation",
    "profile",
    "recruitment",
    "sourcing",
    "gig",
    "billing",
    "licensing",
    "communication",
    "integration",
    "analytics",
    "campus",
    "market",
    "support",
    "community",
    "learning",
    "public",
]

DOMAIN_RULES: list[dict[str, str]] = [
    {
        "title": "Canonical person-owned candidate profile",
        "rule": "A user has at most one canonical candidate profile; university and employer data stays tenant-owned.",
        "enforcement": "Database constraint and tenant model",
        "evidence": "profile.candidate_profile.user_account_id UNIQUE; tenant_id-scoped workspace tables",
    },
    {
        "title": "One canonical application per hiring relationship",
        "rule": "Applications belong to the job-owning tenant. University visibility uses explicit candidate-approved grants, not duplicate application rows.",
        "enforcement": "Foreign keys, uniqueness, RLS, and workflow policy",
        "evidence": "recruitment.application; application_visibility_grant; migrations V002-V003, V015",
    },
    {
        "title": "Recruiter job scope",
        "rule": "Recruiter access to job and candidate pipeline data requires an active assignment to that job.",
        "enforcement": "RLS policy plus backend authorization",
        "evidence": "recruitment.job_team_member; migrations V007, V009",
    },
    {
        "title": "Consultant candidate access",
        "rule": "Candidate submissions require an accepted sourcing engagement; candidate blocks must deny access.",
        "enforcement": "Workflow trigger, grants, and backend policy",
        "evidence": "sourcing.consultant_engagement; sourcing.sourced_candidate; migrations V009, V011",
    },
    {
        "title": "Gig capacity and worker conflicts",
        "rule": "Acceptances lock the request and update capacity atomically; an assigned worker cannot have overlapping active time windows.",
        "enforcement": "Workflow function and GiST exclusion constraint",
        "evidence": "gig.accept_gig_application(); gig.gig_assignment; migrations V004, V017, V020",
    },
    {
        "title": "Wallet history and idempotency",
        "rule": "Wallet changes use idempotency keys and append-only ledger entries; each entry currency must match its wallet, and corrections use compensating entries.",
        "enforcement": "Transactional functions, append-only trigger, and composite currency foreign key",
        "evidence": "billing.wallet_ledger_entry; billing.debit_wallet(); migrations V005, V010, V016, V023-V024",
    },
    {
        "title": "Subscription periods do not overlap",
        "rule": "Active subscription periods for a licence are prevented from overlapping.",
        "enforcement": "GiST exclusion constraint",
        "evidence": "licensing.subscription_period; migration V005",
    },
    {
        "title": "Campus records stay tenant-scoped",
        "rule": "Campus records are scoped to a university tenant; linked jobs retain their employer owner, and placement eligibility requires an active affiliation, live placement-purpose consent, and no candidate block.",
        "enforcement": "Composite foreign keys, authorization trigger, and RLS policies",
        "evidence": "campus schema; migrations V021-V023",
    },
    {
        "title": "Job and gig lifecycle transitions",
        "rule": "Job updates require the next row version and a legal status transition; gig assignments allow only legal transitions, release capacity on cancellation, and may be rated only after completion.",
        "enforcement": "Optimistic-lock and lifecycle triggers",
        "evidence": "recruitment.job_requirement; gig.gig_assignment; gig.gig_rating; migrations V023-V024",
    },
    {
        "title": "India phone format",
        "rule": "For country code IN, phone values must use E.164 with the +91 dialing prefix. IN is the ISO country code, not the dialing prefix.",
        "enforcement": "V030 adds checks for declared India numbers on accounts and candidate phone contacts. Changes to a phone or country reset verification.",
        "evidence": "identity.user_account.phone_country_code, phone_e164; profile.candidate_contact.contact_value",
    },
]

ANALYTICS_VIEWS: list[dict[str, str]] = [
    {
        "name": "analytics.agg_job_source_day",
        "purpose": "Restricted mart counts by tenant, job version, submission day, source and current status as of refresh.",
        "measure": "applications",
    },
    {
        "name": "analytics.v_job_funnel",
        "purpose": "Current status counts by tenant and job. Each application occupies one status. Prior stages require history.",
        "measure": "total_applications, shortlisted, interviews, offers, joined",
    },
    {
        "name": "analytics.v_application_pipeline",
        "purpose": "Application counts by job and status, with first and latest submission timestamps.",
        "measure": "application_count, first_application_at, latest_application_at",
    },
    {
        "name": "analytics.v_gig_request_capacity",
        "purpose": "Gig request state, time window, capacity, accepted workers, and remaining capacity.",
        "measure": "capacity, accepted_count, remaining_capacity",
    },
]

ANALYTICS_QUERIES: list[dict[str, str]] = [
    {
        "title": "Current application statuses by job",
        "description": "Compare application totals and current statuses. These counts cannot measure transitions between stages.",
        "sql": """SELECT tenant_id, job_requirement_id, total_applications, shortlisted,
       interviews, offers, joined
FROM analytics.v_job_funnel
ORDER BY total_applications DESC
LIMIT 50;""",
    },
    {
        "title": "Application pipeline by status",
        "description": "Inspect status mix and submission recency for each job.",
        "sql": """SELECT tenant_id, job_requirement_id, application_status_key, application_count,
       first_application_at, latest_application_at
FROM analytics.v_application_pipeline
ORDER BY latest_application_at DESC NULLS LAST
LIMIT 100;""",
    },
    {
        "title": "Open gig capacity",
        "description": "Find upcoming open gigs and their remaining worker capacity.",
        "sql": """SELECT tenant_id, gig_request_id, title, capacity, accepted_count,
       remaining_capacity, start_at, end_at
FROM analytics.v_gig_request_capacity
WHERE request_status_key = 'gig_request_status.open'
  AND start_at > now()
ORDER BY start_at
LIMIT 100;""",
    },
    {
        "title": "Duplicate-like candidate names",
        "description": "A data-quality check useful for the synthetic benchmark; names are deliberately repeated.",
        "sql": """SELECT lower(full_name) AS normalized_name, count(*) AS profile_count
FROM profile.candidate_profile
GROUP BY lower(full_name)
HAVING count(*) > 1
ORDER BY profile_count DESC
LIMIT 100;""",
    },
    {
        "title": "Profile access by purpose, last 30 days",
        "description": "Review recent candidate-profile access events by tenant and access type.",
        "sql": """SELECT tenant_id, access_type_key, count(*) AS access_count
FROM recruitment.profile_access_event
WHERE occurred_at >= now() - interval '30 days'
GROUP BY tenant_id, access_type_key
ORDER BY access_count DESC;""",
    },
    {
        "title": "Campus placement outcomes (V021)",
        "description": "Summarize evaluated candidates by tenant, placement drive, and eligibility status. Requires migration V021.",
        "sql": """SELECT pd.tenant_id, pd.drive_code, pd.title, pe.eligibility_status,
       count(*) AS candidate_count, round(avg(pe.cgpa), 2) AS average_cgpa
FROM campus.placement_drive pd
JOIN campus.placement_eligibility pe
  ON pe.placement_drive_id = pd.id AND pe.tenant_id = pd.tenant_id
GROUP BY pd.tenant_id, pd.drive_code, pd.title, pe.eligibility_status
ORDER BY pd.tenant_id, pd.drive_code, pe.eligibility_status;""",
    },
    {
        "title": "India salary benchmarks (V021)",
        "description": "Compare compensation percentiles by role, city, experience band, and reporting period. Requires migration V021.",
        "sql": """SELECT role_title, city, experience_band, currency_code, period_label,
       p25_amount, p50_amount, p75_amount, sample_size
FROM market.salary_benchmark
WHERE country_code = 'IN'
ORDER BY period_label DESC, role_title, city NULLS FIRST
LIMIT 100;""",
    },
    {
        "title": "Trending demand by snapshot (V021)",
        "description": "Inspect ranked skills, roles, cities, and industries for a selected market snapshot. Requires migration V021.",
        "sql": """SELECT snapshot_date, entity_type, entity_key, country_code,
       demand_count, growth_pct, rank_position
FROM market.trending_snapshot
WHERE country_code = 'IN'
ORDER BY snapshot_date DESC, rank_position
LIMIT 100;""",
    },
]


def format_data_type(col: dict[str, Any]) -> str:
    raw_type = col.get("type") or "text"
    t_map = {
        "character varying": "VARCHAR",
        "character": "CHAR",
        "timestamp with time zone": "TIMESTAMPTZ",
        "timestamp without time zone": "TIMESTAMP",
        "double precision": "DOUBLE PRECISION",
        "boolean": "BOOLEAN",
        "integer": "INTEGER",
        "bigint": "BIGINT",
        "smallint": "SMALLINT",
        "numeric": "NUMERIC",
        "uuid": "UUID",
        "text": "TEXT",
        "jsonb": "JSONB",
        "date": "DATE",
        "inet": "INET",
        "tstzrange": "TSTZRANGE",
    }
    base = t_map.get(raw_type.lower(), raw_type.upper())
    max_len = col.get("character_maximum_length")
    prec = col.get("precision")
    if base in ("VARCHAR", "CHAR") and max_len and str(max_len) != "null":
        base = f"{base}({max_len})"
    elif base == "NUMERIC" and isinstance(prec, dict):
        precision = prec.get("precision")
        scale = prec.get("scale")
        if precision is not None and scale is not None:
            base = f"{base}({precision},{scale})"
    elif base == "NUMERIC" and prec and str(prec) != "null":
        base = f"{base}({prec})"
    if col.get("is_array"):
        base = f"{base}[]"
    return base


SAMPLE_VALUES: dict[tuple[str, str, str], str] = {
    ("campus", "placement_drive", "min_cgpa"): "7.50",
    ("campus", "placement_drive", "max_active_backlogs"): "1",
    ("campus", "placement_drive", "drive_status"): "open",
    ("campus", "placement_drive", "title"): "Graduate hiring 2026",
    ("campus", "placement_eligibility", "cgpa"): "8.20",
    ("campus", "placement_eligibility", "active_backlogs"): "0",
    ("campus", "placement_eligibility", "eligibility_status"): "eligible",
    ("campus", "academic_program", "name"): "Computer Science",
    ("campus", "academic_department", "name"): "Engineering",
    ("campus", "academic_batch", "start_year"): "2022",
    ("market", "company_rating", "overall_rating"): "4.10",
    ("market", "company_rating", "culture_rating"): "4.25",
    ("market", "company_rating", "compensation_rating"): "3.95",
    ("market", "salary_benchmark", "p25_amount"): "650000.00",
    ("market", "salary_benchmark", "p50_amount"): "750000.00",
    ("market", "salary_benchmark", "p75_amount"): "920000.00",
    ("market", "trending_snapshot", "entity_type"): "skill",
    ("market", "trending_snapshot", "entity_key"): "PostgreSQL",
    ("analytics", "dim_day", "month_start"): "2026-06-01",
    ("integration", "gig_provider_binding", "worker_login"): "[restricted database role]",
    ("master", "country", "country_name"): "India",
    ("master", "currency", "currency_name"): "Indian Rupee",
    ("master", "lookup_translation", "lookup_key"): "application_status.applied",
    ("master", "lookup_value", "lookup_key"): "application_status.applied",
    ("master", "lookup_value", "code"): "applied",
    ("master", "skill", "canonical_name"): "Python",
    ("master", "skill_alias", "alias_text"): "Python 3",
    ("identity", "user_account", "email"): "candidate@example.invalid",
    ("identity", "consent_record", "policy_version"): "privacy-notice-2026-01",
    ("identity", "consent_record", "capture_channel"): "web_signup",
    ("identity", "consent_record", "evidence_reference"): "consent-record/synthetic-0001",
    ("identity", "identity_verification", "verification_type"): "email",
    ("identity", "identity_verification", "provider_subject_token"): "[redacted synthetic value]",
    ("identity", "user_account", "external_auth_issuer"): "https://idp.example.invalid/issuer",
    ("identity", "user_account", "phone_country_code"): "IN",
    ("identity", "user_account", "phone_e164"): "+91XXXXXXXXXX (synthetic format)",
    ("identity", "user_account", "date_of_birth"): "2003-04-12",
    ("identity", "user_account", "preferred_language"): "en",
    ("identity", "user_account", "account_status_key"): "account_status.active",
    ("tenant", "tenant", "tenant_code"): "AAROHAN-UNI",
    ("tenant", "tenant", "tenant_name"): "Aarohan Institute of Technology",
    ("tenant", "tenant", "tenant_type_key"): "tenant_type.university",
    ("tenant", "tenant", "default_country_code"): "IN",
    ("security", "audit_event", "resource_type"): "application",
    ("security", "audit_event", "user_agent"): "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/131",
    ("security", "error_event", "service_name"): "talentra-api",
    ("security", "error_event", "message"): "Synthetic test event: required application field was missing.",
    ("security", "platform_access_session", "reason"): "Review a reported tenant-isolation alert.",
    ("security", "role_definition", "role_name"): "Recruiter",
    ("organisation", "organisation", "legal_name"): "Nila Analytics India Private Limited",
    ("organisation", "organisation", "display_name"): "Nila Analytics",
    ("organisation", "organisation", "registration_country_code"): "IN",
    ("organisation", "organisation", "verification_status_key"): "verification_status.verified",
    ("organisation", "organisation_location", "city_name"): "Bengaluru",
    ("organisation", "organisation_location", "country_code"): "IN",
    ("organisation", "organisation_location", "location_name"): "Engineering Office",
    ("organisation", "organisation_location", "address_line_1"): "Outer Ring Road, Bengaluru",
    ("organisation", "organisation_location", "address_line_2"): "Karnataka, India",
    ("organisation", "organisation_location", "region_name"): "Karnataka",
    ("organisation", "organisation_location", "time_zone"): "Asia/Kolkata",
    ("organisation", "organisation_membership", "organisation_role_key"): "organisation_role.admin",
    ("organisation", "verification_event", "verification_type"): "company_registration",
    ("profile", "candidate_profile", "full_name"): "Aarav Narayan (synthetic)",
    ("profile", "candidate_profile", "headline"): "Graduate Software Engineer | Python | SQL",
    ("profile", "candidate_profile", "summary"): "Final-year computer science student seeking a backend engineering role.",
    ("profile", "candidate_profile", "current_country_code"): "IN",
    ("profile", "candidate_profile", "current_city_name"): "Bengaluru",
    ("profile", "candidate_profile", "total_experience_months"): "0",
    ("profile", "candidate_profile", "profile_visibility_key"): "profile_visibility.discoverable",
    ("profile", "candidate_profile", "profile_completion_score"): "72.50",
    ("profile", "candidate_contact", "contact_value"): "candidate@example.invalid",
    ("profile", "candidate_contact", "contact_type_key"): "contact_type.email",
    ("profile", "candidate_contact", "visibility_key"): "visibility.granted",
    ("profile", "candidate_tenant_affiliation", "external_student_or_member_ref"): "AAROHAN-CSE-2026-001",
    ("profile", "blocked_party", "block_reason_key"): "block_reason.unwanted_contact",
    ("profile", "candidate_education", "institution_name"): "Aarohan Institute of Technology",
    ("profile", "candidate_education", "qualification_key"): "qualification.bachelors",
    ("profile", "candidate_education", "field_of_study"): "Computer Science and Engineering",
    ("profile", "candidate_education", "grade_value"): "8.2",
    ("profile", "candidate_education", "grade_scale"): "10-point CGPA",
    ("profile", "candidate_education", "country_code"): "IN",
    ("profile", "candidate_experience", "organisation_name"): "Nila Analytics India Private Limited",
    ("profile", "candidate_experience", "job_title"): "Software Engineering Intern",
    ("profile", "candidate_experience", "description"): "Built and tested an internal hiring workflow API.",
    ("profile", "candidate_skill", "proficiency_key"): "proficiency.working",
    ("profile", "candidate_skill", "years_experience"): "1.5",
    ("profile", "candidate_language", "language_code"): "en",
    ("profile", "candidate_language", "proficiency_key"): "proficiency.advanced",
    ("profile", "candidate_project", "project_name"): "Hiring Funnel API",
    ("profile", "candidate_project", "role_name"): "Backend developer",
    ("profile", "candidate_project", "project_url"): "https://code.example.invalid/hiring-funnel",
    ("profile", "candidate_project", "outcome"): "Reduced duplicate application submissions with an idempotent API endpoint.",
    ("profile", "job_search_event", "query_text"): "graduate software engineer Bengaluru",
    ("profile", "resume_document", "object_storage_key"): "resumes/synthetic-candidate-0001/cv-v1.pdf",
    ("profile", "resume_document", "file_name"): "aarav_narayan_resume.pdf",
    ("profile", "resume_document", "mime_type"): "application/pdf",
    ("profile", "resume_template", "template_name"): "Graduate Engineer CV",
    ("profile", "resume_template_translation", "help_text"): "Add recent education, project work, and relevant technical skills.",
    ("profile", "self_assessment_response", "question_key"): "backend_project_experience",
    ("profile", "v_candidate_discovery", "headline"): "Graduate Software Engineer | Python | SQL",
    ("recruitment", "job_requirement", "public_id"): "TAL-IN-BLR-2026-001",
    ("recruitment", "job_requirement", "title"): "Graduate Software Engineer",
    ("recruitment", "job_requirement", "description"): "Develop and test backend APIs for a hiring platform; collaborate with product and data teams.",
    ("recruitment", "job_requirement", "job_category_key"): "job_category.permanent",
    ("recruitment", "job_requirement", "employment_type_key"): "employment_type.permanent",
    ("recruitment", "job_requirement", "work_arrangement_key"): "work_arrangement.hybrid",
    ("recruitment", "job_requirement", "job_status_key"): "job_status.published",
    ("recruitment", "job_requirement", "seniority_key"): "seniority.entry",
    ("recruitment", "job_requirement", "country_code"): "IN",
    ("recruitment", "job_requirement", "city_name"): "Bengaluru",
    ("recruitment", "job_requirement", "positions_available"): "2",
    ("recruitment", "job_requirement", "minimum_experience_months"): "0",
    ("recruitment", "job_requirement", "maximum_experience_months"): "24",
    ("recruitment", "job_requirement", "salary_min"): "600000.00",
    ("recruitment", "job_requirement", "salary_max"): "900000.00",
    ("recruitment", "job_requirement", "salary_currency_code"): "INR",
    ("recruitment", "job_requirement", "salary_period_key"): "salary_period.year",
    ("recruitment", "application", "application_status_key"): "application_status.applied",
    ("recruitment", "application", "application_source_key"): "application_source.campus",
    ("recruitment", "application", "attempt_number"): "1",
    ("recruitment", "application", "cover_note"): "I am interested in backend engineering and have built projects with Python and PostgreSQL.",
    ("recruitment", "application_answer", "answer_text"): "I built a course project using Python, PostgreSQL, and automated tests.",
    ("recruitment", "application_status_event", "previous_status_key"): "application_status.applied",
    ("recruitment", "application_status_event", "new_status_key"): "application_status.screening",
    ("recruitment", "application_status_event", "note"): "Initial application review completed.",
    ("recruitment", "candidate_referral", "referral_status"): "pending",
    ("recruitment", "job_requirement", "source_system"): "talentra.demo",
    ("recruitment", "question_option", "option_text"): "Yes, I have used PostgreSQL.",
    ("recruitment", "questionnaire_question", "question_text"): "Describe a project where you used PostgreSQL.",
    ("recruitment", "questionnaire_question", "question_type_key"): "question_type.text",
    ("sourcing", "outreach_event", "channel_key"): "outreach_channel.email",
    ("sourcing", "outreach_event", "outcome_key"): "outreach_outcome.sent",
    ("sourcing", "outreach_event", "provider_reference"): "email-delivery/synthetic-0001",
    ("communication", "notification_delivery", "channel_key"): "notification_channel.email",
    ("communication", "notification_preference", "channel_key"): "notification_channel.email",
    ("gig", "gig_worker_profile", "public_name"): "Mira Sen (synthetic)",
    ("gig", "gig_worker_profile", "bio"): "Presentation designer in Bengaluru specialising in clear hiring and analytics decks.",
    ("gig", "gig_worker_profile", "home_country_code"): "IN",
    ("gig", "gig_service_offering", "title"): "Hiring analytics presentation design",
    ("gig", "gig_service_offering", "description"): "Design a concise, accessible presentation for a hiring analytics review.",
    ("gig", "gig_service_offering", "rate_amount"): "1500.00",
    ("gig", "gig_service_offering", "currency_code"): "INR",
    ("gig", "gig_request", "public_id"): "TAL-GIG-BLR-2026-001",
    ("gig", "gig_request", "title"): "Prepare a hiring analytics presentation",
    ("gig", "gig_request", "description"): "Prepare a 10-slide presentation summarising monthly hiring funnel metrics.",
    ("gig", "gig_request", "service_category_key"): "gig_service_category.design",
    ("gig", "gig_request", "request_status_key"): "gig_request_status.open",
    ("gig", "gig_request", "capacity"): "1",
    ("gig", "gig_request", "accepted_count"): "0",
    ("gig", "gig_request", "pricing_type_key"): "gig_pricing_type.fixed",
    ("gig", "gig_request", "price_amount"): "8000.00",
    ("gig", "gig_request", "currency_code"): "INR",
    ("gig", "external_fulfilment_reference", "external_reference"): "FULFILMENT-SYNTH-2026-001",
    ("gig", "external_fulfilment_reference", "external_status"): "accepted",
    ("gig", "gig_application", "cover_note"): "I can share the first draft within two business days and include an accessible source file.",
    ("gig", "gig_rating", "review_text"): "Delivered the presentation on time with clear charts and accessible slide layouts.",
    ("gig", "worker_availability", "availability_status_key"): "gig_availability_status.available",
    ("gig", "worker_availability", "available_window"): '["2026-06-15 09:00:00+05:30","2026-06-15 17:00:00+05:30")',
    ("gig", "worker_list_entry", "list_type_key"): "gig_worker_list_type.favourite",
    ("gig", "worker_list_entry", "note"): "Strong presentation design and reliable delivery.",
    ("billing", "wallet", "currency_code"): "INR",
    ("billing", "wallet", "available_balance"): "50000.00",
    ("billing", "wallet_ledger_entry", "entry_type_key"): "wallet_entry_type.debit",
    ("billing", "wallet_ledger_entry", "amount"): "-1500.00",
    ("billing", "wallet_ledger_entry", "balance_after"): "48500.00",
    ("billing", "wallet_ledger_entry", "idempotency_key"): "invoice-payment-2026-0001",
    ("billing", "wallet_ledger_entry", "request_hash"): hashlib.sha256(b"talentra-synthetic-ledger-request").hexdigest(),
    ("billing", "invoice", "invoice_number"): "NILA-INV-2026-001",
    ("billing", "payment_order", "provider_order_ref"): "test-order-2026-0001",
    ("billing", "payment_order", "idempotency_key"): "payment-order-2026-0001",
    ("billing", "refund", "provider_ref"): "test-refund-2026-0001",
    ("billing", "subscription_plan", "plan_name"): "Growth Hiring Plan",
    ("billing", "wallet_ledger_entry", "reference_type"): "invoice_payment",
    ("licensing", "registered_device", "device_type_key"): "device_type.desktop",
    ("licensing", "registered_device", "device_name"): "Windows laptop",
    ("licensing", "user_session", "end_reason_key"): "session_end_reason.logout",
    ("licensing", "user_session", "ip_address"): "[redacted synthetic address]",
    ("licensing", "user_session", "user_agent"): "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/131",
    ("communication", "notification_delivery", "provider_message_ref"): "message/synthetic-0001",
    ("communication", "notification_delivery", "template_key"): "application_status_update",
    ("campus", "academic_department", "code"): "CSE",
    ("campus", "academic_department", "name"): "Computer Science and Engineering",
    ("campus", "academic_program", "code"): "BTECH-CSE",
    ("campus", "academic_program", "name"): "B.Tech Computer Science and Engineering",
    ("campus", "academic_program", "degree_level"): "UG",
    ("campus", "academic_program", "duration_years"): "4",
    ("campus", "academic_batch", "batch_label"): "CSE 2026",
    ("campus", "academic_batch", "start_year"): "2022",
    ("campus", "academic_batch", "graduation_year"): "2026",
    ("campus", "placement_drive", "drive_code"): "DRIVE-2026-03",
    ("campus", "placement_drive", "title"): "2026 Graduate Engineering Drive",
    ("campus", "placement_drive", "drive_status"): "open",
    ("campus", "placement_eligibility", "eligibility_status"): "eligible",
    ("market", "salary_benchmark", "role_title"): "Graduate Software Engineer",
    ("market", "salary_benchmark", "country_code"): "IN",
    ("market", "salary_benchmark", "city"): "Bengaluru",
    ("market", "salary_benchmark", "experience_band"): "0-2y",
    ("market", "salary_benchmark", "currency_code"): "INR",
    ("market", "salary_benchmark", "p25_amount"): "500000.00",
    ("market", "salary_benchmark", "p50_amount"): "700000.00",
    ("market", "salary_benchmark", "p75_amount"): "900000.00",
    ("market", "salary_benchmark", "sample_size"): "120",
    ("market", "salary_benchmark", "period_label"): "2026-Q4",
    ("integration", "external_record_map", "source_system"): "talentra.demo",
    ("integration", "external_record_map", "entity_type"): "application",
    ("integration", "external_record_map", "sync_direction"): "outbound",
    ("integration", "inbox_event", "event_type"): "payment.succeeded",
    ("integration", "inbox_event", "last_error"): "Retry scheduled after provider timeout.",
    ("integration", "outbox_event", "aggregate_type"): "application",
    ("integration", "outbox_event", "event_type"): "application.submitted",
    ("integration", "outbox_event", "idempotency_key"): "application.submitted.synthetic-0001",
    ("integration", "outbox_event", "last_error"): "Retry scheduled after provider timeout.",
    ("integration", "sync_conflict", "source_system"): "talentra.demo",
    ("integration", "sync_conflict", "entity_type"): "candidate_profile",
    ("integration", "sync_conflict", "conflict_type"): "updated_at_mismatch",
    ("integration", "sync_event", "source_system"): "talentra.demo",
    ("integration", "sync_event", "entity_type"): "job_requirement",
    ("integration", "sync_event", "direction"): "outbound",
    ("support", "faq_article", "article_key"): "candidate-profile-privacy",
    ("support", "faq_article", "body_markdown"): "Contact details are shared only for the purpose and tenant approved by the candidate.",
    ("support", "support_ticket", "subject"): "Candidate cannot view application status",
    ("community", "community_post", "body"): "What helped you prepare for your first backend engineering interview?",
    ("learning", "course_catalog", "course_name"): "Foundations of PostgreSQL for Application Developers",
    ("learning", "course_catalog", "course_url"): "https://learning.example.invalid/postgresql-foundations",
    ("learning", "course_enrolment", "enrolment_status"): "in_progress",
    ("learning", "course_enrolment", "certificate_reference"): "CERT-SYNTH-2026-001",
    ("public", "tal_schema_migration", "version"): "V022",
    ("public", "tal_schema_migration", "file_name"): "V022__campus_consent_and_cross_tenant_integrity.sql",
    ("public", "tal_schema_migration", "checksum"): hashlib.sha256(b"talentra-synthetic-migration-checksum").hexdigest(),
}

SAMPLE_LOOKUP_VALUES = {
    "tenant_status_key": "tenant_status.active",
    "membership_status_key": "membership_status.active",
    "organisation_type_key": "organisation_type.employer",
    "verification_status_key": "verification_status.verified",
    "profile_visibility_key": "profile_visibility.discoverable",
    "profile_status_key": "profile_status.active",
    "contact_type_key": "contact_type.email",
    "visibility_key": "visibility.granted",
    "qualification_key": "qualification.bachelors",
    "proficiency_key": "proficiency.working",
    "affiliation_type_key": "affiliation_type.student",
    "purpose_key": "grant_purpose.placement_support",
    "job_category_key": "job_category.permanent",
    "employment_type_key": "employment_type.permanent",
    "work_arrangement_key": "work_arrangement.hybrid",
    "job_status_key": "job_status.published",
    "seniority_key": "seniority.entry",
    "salary_period_key": "salary_period.year",
    "member_role_key": "job_member_role.recruiter",
    "application_status_key": "application_status.applied",
    "application_source_key": "application_source.campus",
    "engagement_status_key": "engagement_status.accepted",
    "sourced_candidate_status_key": "sourced_candidate_status.submitted",
    "gig_worker_status_key": "gig_worker_status.active",
    "service_category_key": "gig_service_category.design",
    "category_key": "gig_service_category.design",
    "rate_unit_key": "gig_rate_unit.fixed",
    "request_status_key": "gig_request_status.open",
    "pricing_type_key": "gig_pricing_type.fixed",
    "gig_application_status_key": "gig_application_status.applied",
    "wallet_status_key": "wallet_status.active",
    "entry_type_key": "wallet_entry_type.debit",
    "invoice_status_key": "invoice_status.issued",
    "payment_status_key": "payment_status.succeeded",
    "licence_status_key": "licence_status.active",
    "notification_type_key": "notification_type.application_update",
    "channel_key": "notification_channel.email",
    "delivery_status_key": "notification_delivery_status.queued",
    "outbox_status_key": "outbox_status.pending",
    "inbox_status_key": "inbox_status.received",
    "ticket_status_key": "ticket_status.open",
    "priority_key": "support_priority.normal",
    "access_type_key": "profile_access_type.view",
    "organisation_role_key": "organisation_role.admin",
    "block_reason_key": "block_reason.unwanted_contact",
    "question_type_key": "question_type.text",
    "outcome_key": "outreach_outcome.sent",
    "availability_status_key": "gig_availability_status.available",
    "list_type_key": "gig_worker_list_type.favourite",
    "device_type_key": "device_type.desktop",
    "end_reason_key": "session_end_reason.logout",
}


def sample_data_for_column(
    schema: str,
    table: str,
    col: dict[str, Any],
    fk_target: str | None,
    is_pk: bool,
) -> str:
    """Return a representative synthetic example; never a live person or credential."""
    name = col["name"].lower()
    curated = SAMPLE_VALUES.get((schema, table, name))
    if curated:
        return curated

    if any(token in name for token in ("secret", "token", "password", "tax_id", "national_id", "bank", "iban", "card", "auth_subject", "source_ip")):
        return "[redacted synthetic value]"
    if name in ("email", "email_address"):
        return "candidate@example.invalid"
    if name in ("phone_e164", "phone_number", "phone"):
        return "+91XXXXXXXXXX (synthetic format)"
    if col.get("type") in ("date", "integer", "bigint", "smallint") and name.endswith("_key"):
        return "2026-06-15" if col["type"] == "date" else "1001"
    if name.endswith("_key"):
        default = str(col.get("default") or "")
        literal = re.search(r"'([^']+)'", default)
        return literal.group(1) if literal else SAMPLE_LOOKUP_VALUES.get(name, "[valid lookup key for this domain]")
    if name in ("country_code", "current_country_code", "home_country_code", "default_country_code", "phone_country_code"):
        return "IN"
    if name in ("currency_code", "salary_currency_code"):
        return "INR"
    if name.endswith("_language") or name in ("language_code", "preferred_language"):
        return "en"
    if "hash" in name or name.endswith("_checksum"):
        digest = hashlib.sha256(f"talentra-synthetic:{schema}.{table}.{name}".encode()).hexdigest()
        return digest
    if name.endswith("_at") or "timestamp" in col.get("type", "").lower():
        return "2026-06-15 09:00:00+05:30"
    if col.get("type") == "date":
        return "2003-04-12" if name == "date_of_birth" else "2026-06-15"
    if col.get("type") == "boolean":
        return "true"
    if col.get("type") == "jsonb":
        return '{"source":"synthetic-demo","purpose":"job_application"}'
    if col.get("type") == "uuid" and not fk_target:
        return "00000000-0000-4000-8000-000000000001"
    if is_pk and col.get("type") in ("bigint", "integer", "smallint"):
        return "1001"
    if fk_target and col.get("type") == "uuid":
        target = fk_target.split("(", 1)[0]
        target_id = {
            "identity.user_account": "00000000-0000-4000-8000-000000000001",
            "profile.candidate_profile": "00000000-0000-4000-8000-000000000301",
            "tenant.tenant": "00000000-0000-4000-8000-000000000101",
            "organisation.organisation": "00000000-0000-4000-8000-000000000201",
            "recruitment.job_requirement": "00000000-0000-4000-8000-000000000401",
            "recruitment.application": "00000000-0000-4000-8000-000000000501",
            "gig.gig_worker_profile": "00000000-0000-4000-8000-000000000701",
            "billing.wallet": "00000000-0000-4000-8000-000000000901",
        }
        return f"{target_id.get(target, '00000000-0000-4000-8000-000000000101')} (synthetic reference)"
    if name.endswith("_code"):
        return "CSE"
    if name in ("public_id", "job_code", "drive_code"):
        return "TAL-IN-BLR-2026-001"
    if name in ("website_url", "portfolio_url", "profile_url", "url"):
        return "https://portfolio.example.invalid"
    if name.endswith("_id"):
        return "00000000-0000-4000-8000-000000000101"
    if name.endswith("_count") or name in ("capacity", "positions_available", "sample_size"):
        return "1"
    if name.startswith(("min_", "maximum_", "max_")) or name.endswith(("_amount", "_price", "_rate", "_salary")):
        return "750000.00"
    if name in ("start_year", "graduation_year"):
        return "2026"
    if name in ("title", "job_title", "role_title"):
        return "Graduate Software Engineer"
    if name in ("name", "display_name", "public_name", "full_name"):
        return "Aarav Narayan (synthetic)"
    if name in ("legal_name", "organisation_name"):
        return "Nila Analytics India Private Limited"
    if name == "institution_name":
        return "Aarohan Institute of Technology"
    if name in ("description", "summary", "brief"):
        return "Synthetic example for a backend hiring workflow."
    if name in ("city", "city_name", "current_city_name"):
        return "Bengaluru"
    if col.get("type") in ("text", "character varying", "character"):
        return f"[illustrative {humanize_identifier(name)} value]"
    if col.get("type") in ("numeric", "integer", "bigint", "smallint", "double precision"):
        return "1"
    return "[synthetic example]"


def classify_sensitivity(schema: str, table: str, col_name: str) -> str:
    c = col_name.lower()
    t = table.lower()
    s = schema.lower()

    if (s, t, c) == ("profile", "candidate_contact", "contact_value"):
        return "Personal"
    if (s, t, c) == ("integration", "gig_provider_binding", "worker_login"):
        return "Sensitive"
    if s == "campus" and t == "placement_eligibility" and c in (
        "cgpa", "active_backlogs", "eligibility_status", "candidate_access_grant_id",
        "candidate_tenant_affiliation_id",
    ):
        return "Sensitive"
    if s == "analytics" and c == "application_id":
        return "Personal"

    # Explicitly Sensitive
    sensitive_tokens = (
        "password",
        "secret",
        "token",
        "hash",
        "tax_id",
        "national_id",
        "bank",
        "iban",
        "routing",
        "card",
        "external_auth_subject",
        "ip_address",
        "source_ip",
        "device_fingerprint",
        "salary",
        "compensation",
        "hourly_rate",
        "day_rate",
        "balance",
        "amount_minor",
        "fee_",
        "price",
        "webhook_secret",
        "api_key",
        "presign",
        "reason",
        "block",
        "stack_trace",
        "raw_payload",
    )
    if any(tok in c for tok in sensitive_tokens):
        return "Sensitive"

    if s == "billing" and any(k in c for k in ("amount", "currency", "invoice", "payment", "wallet", "tax")):
        return "Sensitive"
    if s == "security" and t in ("error_event", "audit_event", "platform_role_grant"):
        if c in ("metadata", "message", "user_agent", "source_ip", "actor_user_id"):
            return "Sensitive" if c in ("source_ip", "message", "metadata") else "Personal"

    # Personal / PII
    personal_tokens = (
        "email",
        "phone",
        "first_name",
        "last_name",
        "full_name",
        "display_name",
        "legal_name",
        "headline",
        "summary",
        "bio",
        "address",
        "city",
        "postal_code",
        "latitude",
        "longitude",
        "birth",
        "gender",
        "resume",
        "portfolio",
        "linkedin",
        "github",
        "avatar",
        "user_account_id",
        "candidate_profile_id",
        "actor_user_id",
        "worker_profile_id",
        "gig_worker_profile_id",
        "created_by",
        "updated_by",
        "granted_by",
        "reviewed_by",
    )
    if any(tok in c for tok in personal_tokens):
        if s == "organisation" and c in ("display_name", "legal_name", "city_name"):
            return "Public"
        return "Personal"

    if s in ("master",):
        return "Public"
    if s == "recruitment" and t in ("job_requirement", "job_skill", "job_location") and c in (
        "title",
        "description",
        "employment_type_key",
        "work_mode_key",
        "experience_level_key",
        "published_at",
        "closes_at",
    ):
        return "Public"
    if s == "analytics":
        return "Internal"

    return "Internal"


def describe_nullability(col: dict[str, Any], is_pk: bool, fk_target: str | None) -> str:
    nullable = bool(col.get("nullable"))
    c = col["name"].lower()
    default = col.get("default") or ""

    if col["view"]:
        return "YES — View output has no declared NOT NULL constraint."
    if col["generated"]:
        return "YES — PostgreSQL computes the value from the source date."
    if not nullable:
        if is_pk:
            return "NO — Part of the primary key."
        if fk_target:
            return f"NO — Required foreign key referencing `{fk_target}`."
        if default:
            return f"NO — Defaults to `{default}`."
        if c.endswith("_key") or c.endswith("_code"):
            return "NO — Required controlled lookup/status code."
        return "NO — Mandatory business field."

    # Nullable reasons
    if c == "deleted_at":
        return "YES — Soft-delete timestamp; `NULL` while the record is active."
    if c in ("ended_at", "revoked_at", "closed_at", "expires_at", "expired_at", "completed_at", "cancelled_at"):
        return "YES — Lifecycle end timestamp; `NULL` while still active/open."
    if c in ("verified_at", "email_verified_at", "phone_verified_at", "published_at", "accepted_at", "rejected_at", "paid_at", "sent_at", "read_at", "last_login_at"):
        return "YES — Event timestamp; `NULL` until the milestone occurs."
    if c in ("created_by", "updated_by", "granted_by", "approved_by", "reviewed_by", "actor_user_id"):
        return "YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`)."
    if c == "tenant_id":
        return "YES — `NULL` for platform-wide/global records not owned by a single tenant."
    if "salary" in c or "rate" in c or "compensation" in c:
        return "YES — Compensation details may be undisclosed or negotiated."
    if c.startswith("external_"):
        return "YES — Populated only when linked to an external IdP or third-party integration."
    if c in ("email", "phone_e164", "phone_country_code"):
        if col["table"] == "candidate_contact":
            return "YES — Omitted for non-phone contacts and legacy phones with no declared country."
        return "YES — Optional contact channel; user may authenticate with only one verified identifier."
    if c in ("description", "notes", "comment", "bio", "summary", "reason", "metadata", "address_line_2"):
        return "YES — Optional descriptive or supplemental detail."
    if fk_target:
        return f"YES — Optional relationship to `{fk_target}`."
    return "YES — Optional field; omitted when not applicable."


def humanize_identifier(name: str) -> str:
    return name.replace("_", " ").strip()


def describe_column(schema: str, table: str, col: dict[str, Any], is_pk: bool, fk_target: str | None) -> str:
    c = col["name"].lower()
    t = table.lower()
    label = humanize_identifier(c)
    if schema == "analytics" and c == "job_key":
        return "Surrogate key for one observed job version in the application mart."
    if schema == "analytics" and c == "application_id":
        return "Canonical application identifier within the tenant. The mart stores one row per application."
    if schema == "analytics" and c == "month_start":
        return "First calendar day of the month containing day_key."
    if schema == "analytics" and c in ("day_key", "submitted_day"):
        return "Calendar date used to group applications by submission day."
    if schema == "campus" and c == "job_owner_tenant_id":
        return "Employer tenant paired with the requisition ID. The university owns the placement drive."
    if table == "application_visibility_grant" and c == "tenant_id":
        return "Workspace receiving visibility into the canonical application."
    if table == "gig_provider_binding" and c == "worker_login":
        return "Database login bound to a provider worker for this tenant."
    if c == "cancellation_requested_at":
        return "Time the worker requested cancellation. A dispatched assignment can still occupy capacity."
    if c == "provider_observed_at":
        return "Provider observation time used to reject stale fulfilment updates."

    exact: dict[str, str] = {
        "tenant_id": "Owning tenant workspace identifier for multi-tenant isolation and RLS scoping.",
        "user_account_id": "Reference to the global person/user account in `identity.user_account`.",
        "candidate_profile_id": "Reference to the person-owned canonical candidate profile in `profile.candidate_profile`.",
        "organisation_id": "Reference to the employer, university, or agency organisation.",
        "job_requirement_id": "Reference to the job requisition in `recruitment.job_requirement`.",
        "application_id": "Reference to the canonical job application in `recruitment.application`.",
        "row_version": "Optimistic concurrency control counter incremented on updates to prevent lost writes.",
        "idempotency_key": "Caller-supplied deduplication key ensuring retries never create duplicate financial or workflow side effects.",
        "created_at": "UTC timestamp when the record was first created.",
        "updated_at": "UTC timestamp when the record was last modified.",
        "deleted_at": "UTC soft-delete timestamp; non-null indicates logical deletion.",
        "created_by": "User account that created this record (`NULL` if system-generated).",
        "updated_by": "User account that last modified this record (`NULL` if system-generated).",
        "metadata": "Structured JSONB extension payload for non-indexed attributes.",
        "is_active": "Boolean flag indicating whether this record is currently active for selection.",
        "occurred_at": "UTC timestamp when the audited or logged event occurred.",
        "correlation_id": "Distributed request/trace correlation identifier for observability.",
        "request_id": "HTTP/backend request identifier tying database events to API logs.",
        "external_auth_issuer": "OIDC/IdP issuer URL (`iss` claim) for federated authentication.",
        "external_auth_subject": "OIDC/IdP subject identifier (`sub` claim) mapped to this user account.",
        "email": "Normalized lowercase email address.",
        "phone_e164": "Phone number in E.164 international format (`+<country><number>`); when the associated country is `IN`, policy requires the `+91` prefix.",
        "phone_country_code": "ISO 3166-1 alpha-2 country code associated with the phone number (for India use `IN`; the phone number itself uses the `+91` dialing prefix).",
        "salary_min": "Minimum offered compensation amount for the role.",
        "salary_max": "Maximum offered compensation amount for the role.",
        "currency_code": "ISO 4217 three-letter currency code.",
        "country_code": "ISO 3166-1 alpha-2 two-letter country code.",
        "time_window": "Half-open `[start, end)` timestamp range (`TSTZRANGE`) enforced against overlaps via GiST exclusion.",
        "accepted_count": "Current count of accepted gig workers, kept consistent with `capacity` in the same transaction.",
        "capacity": "Maximum number of concurrent workers allowed for this gig request.",
        "lookup_key": "Canonical composite lookup identifier (`<domain_code>.<code>`).",
        "version": "Immutable migration version identifier (e.g., `V001`, `V019`).",
        "checksum": "SHA-256 hex digest of the migration SQL file used to detect post-apply edits.",
    }
    if c in exact:
        return exact[c]
    if c == "id" and is_pk:
        return f"Surrogate `{format_data_type(col)}` primary key for `{schema}.{table}`."
    if schema == "profile" and table == "candidate_contact" and c == "contact_value":
        return "Contact detail value; when the contact type is phone, policy requires E.164 format and the `+91` prefix for country `IN`. V030 adds the number-country field and phone constraint after the original ERD export."
    if is_pk:
        return f"Primary key identifying a row in `{schema}.{table}`."
    if fk_target:
        return f"Foreign key linking `{label}` to `{fk_target}`."
    if c.endswith("_key"):
        return f"Controlled vocabulary key from `master.lookup_value` representing {label.removesuffix(' key')}."
    if c.endswith("_at"):
        return f"UTC timestamp recording when {label.removesuffix(' at')} occurred."
    if c.startswith("is_") or c.startswith("has_") or c.startswith("allow_") or c.startswith("can_"):
        return f"Boolean flag controlling or indicating whether {label}."
    if c.endswith("_count"):
        return f"Aggregate counter tracking the number of {label.removesuffix(' count')}."
    if c.endswith("_minor"):
        return f"Monetary amount stored in integer minor currency units (e.g., paise/cents) to avoid floating-point rounding."
    return f"Stores {label} for `{t.replace('_', ' ')}`."


def build_dictionary() -> tuple[dict[str, Any], str]:
    meta, rls_map, excl_map = build_metadata()
    repository_range = f"V001 to {meta['version']}"
    view_names = {(v["schema"], v["view_name"]) for v in meta.get("views", [])}

    pk_map: dict[tuple[str, str], set[str]] = defaultdict(set)
    for pk in meta.get("pk_info", []):
        pk_map[(pk["schema"], pk["table"])].add(pk["column"])

    fk_refs: dict[tuple[str, str, str], set[str]] = defaultdict(set)
    fk_deletes: dict[tuple[str, str, str], set[str]] = defaultdict(set)
    fk_groups = defaultdict(dict)
    for fk in meta.get("fk_info", []):
        grouped = fk_groups[fk["schema"], fk["table"]].setdefault(
            fk["foreign_key_name"],
            dict(name=fk["foreign_key_name"], target=f"{fk['reference_schema']}.{fk['reference_table']}",
                 local=[], remote=[]),
        )
        grouped["local"].append(fk["column"])
        grouped["remote"].append(fk["reference_column"])
        key = (fk["schema"], fk["table"], fk["column"])
        fk_refs[key].add(f"{fk['reference_schema']}.{fk['reference_table']}({fk['reference_column']})")
        delete_match = re.search(r"\bON\s+DELETE\s+(CASCADE|SET\s+NULL|SET\s+DEFAULT|RESTRICT|NO\s+ACTION)\b", fk.get("fk_def", ""), re.I)
        fk_deletes[key].add(re.sub(r"\s+", " ", delete_match.group(1).upper()) if delete_match else "NO ACTION")
    fk_map = {key: "; ".join(sorted(refs)) for key, refs in fk_refs.items()}
    fk_delete_map = {key: "; ".join(sorted(actions)) for key, actions in fk_deletes.items()}

    idx_by_table = defaultdict(list)
    unique_indexes = defaultdict(list)
    for idx in meta["indexes"]:
        idx_by_table[idx["schema"], idx["table"]].append(idx)
        if idx["unique"] and not idx["primary"]:
            unique_indexes[idx["schema"], idx["table"], idx["name"]].append(idx)
    unique_constraints = defaultdict(list)
    for (schema, table, _), parts in unique_indexes.items():
        label = "UNIQUE"
        if parts[0]["nulls_not_distinct"]:
            label += " NULLS NOT DISTINCT"
        if len(parts) > 1 or parts[0]["predicate"]:
            label += " (" + ", ".join(part["display"] for part in parts) + ")"
        if parts[0]["predicate"]:
            label += " WHERE " + parts[0]["predicate"]
        for part in parts:
            if part["column"]:
                unique_constraints[schema, table, part["column"]].append(label)

    chk_by_table: dict[tuple[str, str], list[str]] = defaultdict(list)
    for chk in meta.get("check_constraints", []):
        chk_by_table[(chk["schema"], chk["table"])].append(chk["expression"])

    cols_by_table: dict[tuple[str, str], list[dict[str, Any]]] = defaultdict(list)
    for col in meta.get("columns", []):
        cols_by_table[(col["schema"], col["table"])].append(col)
    for key in cols_by_table:
        cols_by_table[key].sort(key=lambda c: c.get("ordinal_position", 0))

    tables_by_schema: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for tbl in meta.get("tables", []):
        tables_by_schema[tbl["schema"]].append(tbl)
    for s in tables_by_schema:
        tables_by_schema[s].sort(key=lambda t: (t["table"] if (s, t["table"]) not in view_names else f"~{t['table']}"))

    ordered_schemas = [s for s in SCHEMA_ORDER if s in tables_by_schema] + sorted(
        s for s in tables_by_schema if s not in SCHEMA_ORDER
    )

    total_tables = sum(1 for t in meta["tables"] if (t["schema"], t["table"]) not in view_names)
    total_views = len(view_names)
    total_cols = len(meta["columns"])
    total_fks = len({(k["schema"], k["table"], k["foreign_key_name"]) for k in meta["fk_info"]})
    total_indexes = len({(i["schema"], i["name"]) for i in meta["indexes"]})

    structured_schemas: list[dict[str, Any]] = []
    md_lines: list[str] = [
        "# Talentra Database Data Dictionary",
        "",
        f"> Generated from the migration runner and {repository_range}. Counts include the ledger and view columns. Each foreign key and index counts once.",
        "> Confirm the target database against the migration ledger and catalog before relying on this offline model.",
        "",
        "## Overview",
        "",
        "| Metric | Count |",
        "| --- | ---: |",
        f"| Schemas | {len(ordered_schemas)} |",
        f"| Base Tables | {total_tables} |",
        f"| Views | {total_views} |",
        f"| Columns | {total_cols} |",
        f"| Foreign Keys | {total_fks} |",
        f"| Indexes | {total_indexes} |",
        f"| Check Constraints | {len(meta.get('check_constraints', []))} |",
        f"| Exclusion constraints | {sum(map(len, excl_map.values()))} |",
        f"| Tables with row security enabled | {len(rls_map)} |",
        "",
        "### Sensitivity / PII Legend",
        "",
        "- **`Public`**: Safe reference data or intentionally public catalog/job listing attributes.",
        "- **`Internal`**: Operational identifiers, status keys, and workspace metadata.",
        "- **`Personal`**: Personally identifiable information (PII) such as emails, phone numbers, names, profiles, and user IDs.",
        "- **`Sensitive`**: High-sensitivity data (auth subjects, source IPs, compensation, wallet/payment amounts, secrets/tokens, error payloads).",
        "",
        "## Domain Rules and Review Notes",
        "",
        "- Phone numbers are stored as E.164 values, including the international dialing prefix. When `phone_country_code` is `IN` (ISO 3166-1 alpha-2), `phone_e164` must start with `+91`; store `IN` in the country field, not `91` or `+91`. Do not apply the India prefix rule to users whose country is not `IN`.",
        "- V030 adds the India prefix check on accounts and candidate phone contacts. The personal contact row uses a version counter to reject stale edits.",
        "- Nullable reasons and sensitivity labels are generated using column metadata and naming heuristics. They are present for each documented column, but a domain owner must review their meaning; generated annotations are not proof of policy compliance.",
        "",
        "## Rules and Analytics",
        "",
        "### Domain rule catalog",
        "",
        "| Rule | Invariant | Enforcement | Evidence |",
        "| --- | --- | --- | --- |",
    ]
    for rule in DOMAIN_RULES:
        md_lines.append(
            f"| {rule['title']} | {rule['rule']} | {rule['enforcement']} | {rule['evidence']} |"
        )
    md_lines.extend(
        [
            "",
            "### Analytics",
            "",
            "The interactive HTML is a static catalog with illustrative synthetic sample values; it does not connect to a database or calculate live business totals. Copy the read-only SQL examples in the HTML and run them against a database to analyze its current rows; query results remain subject to the caller's RLS and grants.",
            "The HTML table inspector shows captured schema metadata only. Row counts and disk size are marked unavailable because the page does not connect to a live database.",
            "",
            "| View | Purpose | Measures |",
            "| --- | --- | --- |",
        ]
    )
    for view in ANALYTICS_VIEWS:
        md_lines.append(f"| `{view['name']}` | {view['purpose']} | `{view['measure']}` |")
    md_lines.extend(
        [
            "",
            f"> **Snapshot coverage:** The migration model covers {repository_range}. A table can declare RLS without granting a runtime role permission to read it.",
            "",
        ]
    )
    md_lines.extend(
        [
        "## Schemas",
        "",
        ]
    )

    for s in ordered_schemas:
        s_tables = tables_by_schema[s]
        base_cnt = sum(1 for t in s_tables if (s, t["table"]) not in view_names)
        view_cnt = len(s_tables) - base_cnt
        md_lines.append(
            f"- [`{s}`](#schema-{s}) — {SCHEMA_DESCRIPTIONS.get(s, '')} ({base_cnt} tables"
            + (f", {view_cnt} views)" if view_cnt else ")")
        )
    md_lines.append("")

    for s in ordered_schemas:
        md_lines.extend(
            [
                f"---",
                "",
                f"## Schema `{s}`",
                "",
                f"{SCHEMA_DESCRIPTIONS.get(s, '')}",
                "",
            ]
        )
        schema_entry = {
            "schema": s,
            "description": SCHEMA_DESCRIPTIONS.get(s, ""),
            "tables": [],
        }

        for tbl in tables_by_schema[s]:
            t_name = tbl["table"]
            fq = f"{s}.{t_name}"
            is_view = (s, t_name) in view_names
            kind = "VIEW" if is_view else "BASE TABLE"
            rls_info = rls_map.get(fq.lower(), {"enable": False, "force": False})
            rls_badge = (
                "RLS: Enabled + Forced"
                if rls_info["enable"] and rls_info["force"]
                else ("RLS: Enabled" if rls_info["enable"] else ("VIEW (inherits underlying RLS)" if is_view else "RLS: Disabled"))
            )
            chks = chk_by_table.get((s, t_name), [])
            excls = excl_map.get(fq.lower(), [])

            md_lines.extend(
                [
                    f"### `{fq}` ({kind})",
                    "",
                    f"- **Security:** {rls_badge}",
                ]
            )
            foreign_keys = list(fk_groups[s, t_name].values())
            for fk in foreign_keys:
                md_lines.append(f"- `{fk['name']}` · ({', '.join(fk['local'])}) → "
                                f"`{fk['target']}` ({', '.join(fk['remote'])})")
            if excls:
                md_lines.append(f"- **Exclusion Constraints:** `{'`; `'.join(excls)}`")
            if chks:
                md_lines.extend(f"- Check `{check}`" for check in chks)
            md_lines.extend(
                [
                    "",
                    "| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |",
                    "| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |",
                ]
            )

            table_cols_out = []
            for col in cols_by_table.get((s, t_name), []):
                c_name = col["name"]
                is_pk = c_name in pk_map.get((s, t_name), set())
                fk_target = fk_map.get((s, t_name, c_name))
                unique_keys = unique_constraints.get((s, t_name, c_name), [])
                is_uq = bool(unique_keys)
                dtype = format_data_type(col)
                null_reason = describe_nullability(col, is_pk, fk_target)
                sens = classify_sensitivity(s, t_name, c_name)
                desc = describe_column(s, t_name, col, is_pk, fk_target)
                column_checks = [
                    expression
                    for expression in chks
                    if re.search(rf"(?<![A-Za-z0-9_]){re.escape(c_name)}(?![A-Za-z0-9_])", expression, re.I)
                ]
                check_rule = "; ".join(column_checks) or "—"
                sample_data = sample_data_for_column(s, t_name, col, fk_target, is_pk)

                tags: list[str] = []
                if is_pk:
                    tags.append("PK")
                if fk_target:
                    tags.append("FK")
                if is_uq:
                    tags.extend(unique_keys)
                if col.get("is_identity"):
                    tags.append("IDENTITY")
                if col["generated"]:
                    tags.append(col["generated"])
                if col.get("default"):
                    tags.append(f"DEFAULT `{col['default']}`")
                constraints_str = ", ".join(tags) if tags else "—"

                def esc_md(val: str) -> str:
                    return val.replace("|", "\\|").replace("\n", " ")

                md_lines.append(
                    f"| `{s}` | `{t_name}` | `{c_name}` | `{dtype}` | "
                    f"{'YES' if col.get('nullable') else 'NO'} | {esc_md(col.get('default') or '—')} | "
                    f"{esc_md(constraints_str)} | {esc_md(fk_target or '—')} | "
                    f"{esc_md(fk_delete_map.get((s, t_name, c_name), '—') if fk_target else '—')} | "
                    f"{esc_md(check_rule)} | {esc_md(sample_data)} | {esc_md(desc)} | `{sens}` |"
                )

                table_cols_out.append(
                    {
                        "name": c_name,
                        "type": dtype,
                        "nullable": bool(col.get("nullable")),
                        "nullableReason": null_reason,
                        "insertRequired": (
                            not is_view and not col["generated"] and not bool(col.get("nullable"))
                            and not bool(col.get("default"))
                            and not bool(col.get("is_identity"))
                        ),
                        "nullReason": null_reason,
                        "isPk": is_pk,
                        "fkTarget": fk_target,
                        "isUnique": "UNIQUE" in unique_keys,
                        "uniqueConstraints": unique_keys,
                        "isIdentity": bool(col.get("is_identity")),
                        "generated": col["generated"],
                        "default": col.get("default") or "",
                        "deleteRule": fk_delete_map.get((s, t_name, c_name), "") if fk_target else "",
                        "checkRule": check_rule,
                        "sampleData": sample_data,
                        "description": desc,
                        "sensitivity": sens,
                    }
                )

            md_lines.append("")
            index_groups: dict[str, dict[str, Any]] = {}
            for index in idx_by_table.get((s, t_name), []):
                group = index_groups.setdefault(
                    index["name"],
                    {
                        "name": index["name"],
                        "type": index["index_type"],
                        "unique": bool(index["unique"]),
                        "predicate": index["predicate"],
                        "nullsNotDistinct": index["nulls_not_distinct"],
                        "columns": [],
                    },
                )
                group["columns"].append(
                    (int(index.get("column_position", 0)), index["display"])
                )

            table_indexes = [
                {
                    **index,
                    "columns": [
                        column for _, column in sorted(index["columns"])
                    ],
                }
                for index in index_groups.values()
            ]
            schema_entry["tables"].append(
                {
                    "schema": s,
                    "name": t_name,
                    "fqName": fq,
                    "kind": kind,
                    "rls": rls_badge,
                    "foreignKeys": foreign_keys,
                    "indexes": table_indexes,
                    "checks": chks,
                    "exclusions": excls,
                    "columns": table_cols_out,
                }
            )

        structured_schemas.append(schema_entry)

    payload = {
        "summary": {
            "schemas": len(ordered_schemas),
            "tables": total_tables,
            "views": total_views,
            "columns": total_cols,
            "fks": total_fks,
            "indexes": total_indexes,
            "checks": len(meta.get("check_constraints", [])),
        },
        "repositoryRange": repository_range,
        "domainRules": DOMAIN_RULES,
        "analyticsViews": ANALYTICS_VIEWS,
        "analyticsQueries": ANALYTICS_QUERIES,
        "schemas": structured_schemas,
    }
    return payload, "\n".join(md_lines)


def build_html(payload: dict[str, Any]) -> str:
    data_json = json.dumps(payload, ensure_ascii=False).replace("</", "<\\/")
    repository_range = html.escape(payload["repositoryRange"])
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Talentra — PostgreSQL 18 Data Dictionary</title>
  <style>
    :root {{
      --bg: #0b0f19;
      --panel: #111827;
      --panel-2: #161f33;
      --border: #243047;
      --text: #e5e7eb;
      --muted: #9ca3af;
      --accent: #38bdf8;
      --green: #34d399;
      --amber: #fbbf24;
      --rose: #fb7185;
      --purple: #a78bfa;
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      font-family: Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      background: var(--bg);
      color: var(--text);
      line-height: 1.5;
    }}
    .layout {{
      display: grid;
      grid-template-columns: 280px 1fr;
      min-height: 100vh;
    }}
    aside {{
      background: var(--panel);
      border-right: 1px solid var(--border);
      padding: 20px 16px;
      position: sticky;
      top: 0;
      height: 100vh;
      overflow-y: auto;
    }}
    main {{
      padding: 24px 32px;
      max-width: 1400px;
    }}
    h1 {{ margin: 0 0 6px; font-size: 1.5rem; }}
    .subtitle {{ color: var(--muted); font-size: 0.9rem; margin-bottom: 18px; }}
    .domain-rules {{
      background: var(--panel);
      border: 1px solid var(--border);
      border-left: 4px solid var(--amber);
      border-radius: 8px;
      padding: 12px 14px;
      margin-bottom: 18px;
    }}
    .section-card {{
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 16px;
      margin: 20px 0;
    }}
    .section-card h2 {{ margin: 0 0 6px; font-size: 1.2rem; }}
    .section-intro {{ color: var(--muted); margin: 0 0 14px; font-size: 0.88rem; }}
    .notice {{
      border-left: 4px solid var(--amber);
      background: rgba(251,191,36,0.08);
      padding: 10px 12px;
      border-radius: 6px;
      margin: 10px 0 16px;
      font-size: 0.86rem;
    }}
    .rule-grid, .analytics-grid {{
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));
      gap: 10px;
      margin: 12px 0 18px;
    }}
    .rule-card, .analytics-card {{
      border: 1px solid var(--border);
      border-radius: 9px;
      background: var(--panel-2);
      padding: 12px;
      min-width: 0;
    }}
    .rule-card h3, .analytics-card h3 {{ font-size: 0.95rem; margin: 0 0 6px; }}
    .rule-card p, .analytics-card p {{ margin: 6px 0; font-size: 0.83rem; }}
    .table-scroll {{
      width: 100%;
      overflow: auto;
      max-height: 72vh;
      border: 1px solid var(--border);
      border-radius: 10px;
      background: var(--panel);
    }}
    .dictionary-table {{ min-width: 1900px; }}
    .dictionary-table th {{
      position: sticky;
      top: 0;
      z-index: 2;
      background: #19243a;
    }}
    .dictionary-table td {{ max-width: 360px; }}
    .dictionary-table td.sample {{ min-width: 240px; color: #d1fae5; }}
    .dictionary-table td.rule {{ min-width: 240px; }}
    .dictionary-table td.reference {{ min-width: 220px; }}
    .table-link {{
      border: 0;
      padding: 0;
      background: transparent;
      color: var(--accent);
      cursor: pointer;
      font: inherit;
      text-align: left;
      text-decoration: underline;
      text-decoration-color: rgba(56, 189, 248, 0.35);
      text-underline-offset: 3px;
    }}
    .table-link:hover {{ color: #bae6fd; }}
    .table-dialog {{
      width: min(940px, calc(100vw - 32px));
      max-width: none;
      max-height: 92vh;
      padding: 0;
      color: var(--text);
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 14px;
      box-shadow: 0 24px 80px rgba(0, 0, 0, 0.55);
    }}
    .table-dialog::backdrop {{ background: rgba(3, 8, 20, 0.78); backdrop-filter: blur(4px); }}
    .table-dialog-body {{ max-height: 92vh; overflow: auto; padding: 20px; }}
    .table-dialog-header {{ display: flex; align-items: flex-start; justify-content: space-between; gap: 16px; }}
    .table-dialog-title {{ margin: 10px 0 4px; font-size: 1.35rem; }}
    .table-dialog-meta {{ display: flex; align-items: center; flex-wrap: wrap; gap: 8px; }}
    .table-dialog-close {{
      width: 34px;
      height: 34px;
      flex: 0 0 auto;
      border: 1px solid var(--border);
      border-radius: 8px;
      background: var(--panel-2);
      color: var(--muted);
      cursor: pointer;
      font-size: 1.2rem;
    }}
    .table-dialog-close:hover {{ color: var(--text); border-color: var(--accent); }}
    .detail-stats {{ display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 10px; margin: 18px 0; }}
    .detail-section {{ margin-top: 20px; }}
    .detail-section h3 {{ margin: 0 0 9px; font-size: 0.95rem; }}
    .detail-table-scroll {{ max-height: 340px; overflow: auto; border: 1px solid var(--border); border-radius: 9px; }}
    .detail-table-scroll th {{ position: sticky; top: 0; z-index: 1; background: #19243a; }}
    .detail-table-scroll table {{ min-width: 700px; }}
    .detail-list {{ display: grid; gap: 7px; padding: 0; margin: 0; list-style: none; }}
    .detail-list li {{ padding: 9px 11px; background: var(--panel-2); border: 1px solid var(--border); border-radius: 8px; overflow-wrap: anywhere; }}
    .detail-note {{ margin: 18px 0 0; padding: 10px 12px; border-left: 3px solid var(--amber); background: rgba(251,191,36,0.08); border-radius: 5px; font-size: 0.8rem; color: var(--muted); }}
    .catalog-heading {{ margin: 20px 0 8px; }}
    details.analytics-panel {{ margin: 20px 0; }}
    details.analytics-panel > summary {{
      cursor: pointer;
      font-weight: 700;
      font-size: 1.05rem;
      padding: 4px 0;
    }}
    .analytic-content {{ padding-top: 10px; }}
    .query-card pre {{
      white-space: pre-wrap;
      overflow-x: auto;
      background: var(--bg);
      border: 1px solid var(--border);
      border-radius: 6px;
      padding: 10px;
      font-size: 0.78rem;
    }}
    .query-actions {{ display: flex; align-items: center; gap: 10px; }}
    .query-status {{ font-size: 0.78rem; color: var(--muted); }}
    .bar-row {{ display: grid; grid-template-columns: 130px 1fr 44px; gap: 8px; align-items: center; margin: 7px 0; font-size: 0.8rem; }}
    .bar-track {{ height: 9px; background: var(--bg); border-radius: 8px; overflow: hidden; }}
    .bar-fill {{ height: 100%; background: var(--accent); }}
    .stats {{
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(120px, 1fr));
      gap: 10px;
      margin-bottom: 20px;
    }}
    .stat {{
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 12px 14px;
    }}
    .stat-val {{ font-size: 1.35rem; font-weight: 700; color: var(--accent); }}
    .stat-lbl {{ font-size: 0.78rem; color: var(--muted); text-transform: uppercase; letter-spacing: 0.04em; }}
    .controls {{
      display: flex;
      flex-wrap: wrap;
      gap: 10px;
      align-items: center;
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 12px 14px;
      margin-bottom: 20px;
      position: sticky;
      top: 12px;
      z-index: 10;
    }}
    input[type="search"], select {{
      background: var(--panel-2);
      border: 1px solid var(--border);
      color: var(--text);
      padding: 8px 12px;
      border-radius: 8px;
      font-size: 0.9rem;
    }}
    input[type="search"] {{ flex: 1; min-width: 240px; }}
    .pill {{
      border: 1px solid var(--border);
      background: var(--panel-2);
      color: var(--text);
      padding: 6px 11px;
      border-radius: 999px;
      font-size: 0.8rem;
      cursor: pointer;
    }}
    .pill.active {{
      border-color: var(--accent);
      background: rgba(56, 189, 248, 0.16);
      color: var(--accent);
    }}
    .schema-btn {{
      display: flex;
      justify-content: space-between;
      align-items: center;
      width: 100%;
      background: transparent;
      border: 1px solid transparent;
      color: var(--text);
      padding: 7px 10px;
      border-radius: 8px;
      cursor: pointer;
      font-size: 0.86rem;
      text-align: left;
      margin-bottom: 2px;
    }}
    .schema-btn:hover, .schema-btn.active {{
      background: var(--panel-2);
      border-color: var(--border);
      color: var(--accent);
    }}
    .badge {{
      display: inline-block;
      padding: 2px 8px;
      border-radius: 999px;
      font-size: 0.72rem;
      font-weight: 600;
      border: 1px solid transparent;
      white-space: nowrap;
    }}
    .b-pk {{ background: rgba(251,191,36,0.14); color: var(--amber); border-color: rgba(251,191,36,0.35); }}
    .b-fk {{ background: rgba(56,189,248,0.14); color: var(--accent); border-color: rgba(56,189,248,0.35); }}
    .b-uq {{ background: rgba(167,139,250,0.14); color: var(--purple); border-color: rgba(167,139,250,0.35); }}
    .b-pub {{ background: rgba(52,211,153,0.14); color: var(--green); border-color: rgba(52,211,153,0.35); }}
    .b-int {{ background: rgba(156,163,175,0.14); color: #d1d5db; border-color: rgba(156,163,175,0.3); }}
    .b-per {{ background: rgba(251,191,36,0.14); color: var(--amber); border-color: rgba(251,191,36,0.35); }}
    .b-sen {{ background: rgba(251,113,133,0.14); color: var(--rose); border-color: rgba(251,113,133,0.35); }}
    .b-rls {{ background: rgba(52,211,153,0.12); color: var(--green); border-color: rgba(52,211,153,0.3); }}
    .table-card {{
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 12px;
      margin-bottom: 18px;
      overflow: hidden;
    }}
    .table-head {{
      display: flex;
      flex-wrap: wrap;
      justify-content: space-between;
      align-items: center;
      gap: 8px;
      padding: 12px 16px;
      background: var(--panel-2);
      border-bottom: 1px solid var(--border);
    }}
    .table-title {{ font-weight: 700; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 0.98rem; }}
    .table-meta {{ display: flex; gap: 8px; flex-wrap: wrap; align-items: center; }}
    table {{ width: 100%; border-collapse: collapse; font-size: 0.85rem; }}
    th, td {{
      text-align: left;
      padding: 9px 12px;
      border-bottom: 1px solid var(--border);
      vertical-align: top;
    }}
    th {{ color: var(--muted); font-weight: 600; font-size: 0.76rem; text-transform: uppercase; letter-spacing: 0.04em; }}
    code {{ font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 0.82rem; color: #f3f4f6; }}
    .muted {{ color: var(--muted); }}
    @media (max-width: 900px) {{
      .layout {{ grid-template-columns: 1fr; }}
      aside {{ position: static; height: auto; }}
    }}
    @media (max-width: 620px) {{
      .detail-stats {{ grid-template-columns: repeat(2, minmax(0, 1fr)); }}
      .table-dialog-body {{ padding: 14px; }}
    }}
    .nav-link {{ text-decoration: none; }}
  </style>
</head>
<body>
  <div class="layout">
    <aside>
      <div style="font-weight:700; font-size:1.05rem; margin-bottom:4px;">Talentra Data Dictionary</div>
      <div class="muted" style="font-size:0.8rem; margin-bottom:14px;">PostgreSQL 18 · schema {repository_range}</div>
      <a class="schema-btn nav-link" href="#rules-analytics">Rules &amp; Analytics</a>
      <button class="schema-btn active" data-schema="ALL"><span>All Schemas</span><span id="cnt-all" class="muted"></span></button>
      <div id="schema-nav"></div>
    </aside>
    <main>
      <h1>Talentra Database Data Dictionary</h1>
      <div class="subtitle">Offline PostgreSQL design from {repository_range} and the migration ledger. Each index and foreign key counts once.</div>
      <div class="notice"><strong>Sample values:</strong> illustrative synthetic examples for onboarding and schema understanding, not production data or a seed script. Emails use the reserved <code>.invalid</code> domain; identifiers are illustrative references. The dictionary is static and does not display live database rows.</div>
      <div class="stats" id="stats"></div>
      <div class="controls">
        <input id="search" type="search" placeholder="Search schema, table, column, reference, rule, sample, or description..." />
        <select id="sens-filter">
          <option value="ALL">All Sensitivity</option>
          <option value="Sensitive">Sensitive</option>
          <option value="Personal">Personal</option>
          <option value="Internal">Internal</option>
          <option value="Public">Public</option>
        </select>
        <button class="pill" data-key="PK">PK only</button>
        <button class="pill" data-key="FK">FK only</button>
        <button class="pill" id="export-csv">Export Filtered CSV</button>
      </div>
      <div id="results-meta" class="muted" style="font-size:0.85rem; margin-bottom:12px;"></div>
      <div class="table-scroll">
        <table class="dictionary-table">
          <thead><tr>
            <th>#</th><th>Schema</th><th>Table</th><th>Column</th><th>Data type</th>
            <th>Nullable</th><th>Default</th><th>Key</th><th>References</th>
            <th>On delete</th><th>Rule / check</th><th>Sample data</th>
            <th>Description</th><th>Sensitivity</th>
          </tr></thead>
          <tbody id="content"></tbody>
        </table>
      </div>
      <details id="rules-analytics" class="section-card analytics-panel">
        <summary>Rules &amp; Analytics</summary>
        <div class="analytic-content">
        <p class="section-intro">Business rules and read-only analytics for developers joining or changing project teams.</p>
        <div class="notice"><strong>Static snapshot:</strong> The dictionary covers {repository_range}. Confirm the deployed catalog separately. Metadata analytics run locally in this page; business SQL examples are provided to copy and run against a database. This page does not connect to Neon and does not show live row counts.</div>
        <h3>Schema analytics</h3>
        <div class="stats" id="schema-analytics"></div>
        <div id="sensitivity-chart" aria-label="Column sensitivity distribution"></div>
        <h3>Business rules and enforcement</h3>
        <p class="section-intro">These summaries are based on the checked-in migrations and policy notes. RLS is defense in depth; backend authentication and authorization remain required.</p>
        <div id="rule-catalog" class="rule-grid"></div>
        <h3>Business analytics views</h3>
        <div id="analytics-views" class="analytics-grid"></div>
        <h3>Read-only SQL examples</h3>
        <p class="section-intro">Run these examples with a role authorized for the underlying data. Results depend on the target branch, loaded rows, and RLS policies.</p>
        <div id="analytics-queries" class="analytics-grid"></div>
        </div>
      </details>
    </main>
  </div>
  <dialog id="table-detail" class="table-dialog" aria-labelledby="detail-name">
    <div class="table-dialog-body">
      <div class="table-dialog-header">
        <div>
          <div id="detail-meta" class="table-dialog-meta"></div>
          <h2 id="detail-name" class="table-dialog-title"></h2>
          <p id="detail-description" class="section-intro"></p>
        </div>
        <button id="close-table-detail" class="table-dialog-close" type="button" aria-label="Close table details">×</button>
      </div>
      <div id="detail-stats" class="detail-stats"></div>
      <section class="detail-section">
        <h3 id="detail-column-heading"></h3>
        <div class="detail-table-scroll">
          <table>
            <thead><tr><th>Column</th><th>Type</th><th>Null</th><th>Keys</th><th>Reference</th></tr></thead>
            <tbody id="detail-columns"></tbody>
          </table>
        </div>
      </section>
      <section class="detail-section">
        <h3>Foreign keys in column order</h3>
        <ul id="detail-foreign" class="detail-list"></ul>
      </section>
      <section class="detail-section">
        <h3>Indexes</h3>
        <ul id="detail-indexes" class="detail-list"></ul>
      </section>
      <section class="detail-section">
        <h3>Checks and exclusions</h3>
        <ul id="detail-constraints" class="detail-list"></ul>
      </section>
      <p class="detail-note">This is captured schema metadata ({repository_range}), not a live database connection. Record counts and disk size are unavailable here; use a read-only query on the intended database to obtain current values.</p>
    </div>
  </dialog>
  <script>
    const DICT = {data_json};
    let activeSchema = "ALL";
    let keyFilter = null;

    const sensBadge = (s) => {{
      const cls = s === "Sensitive" ? "b-sen" : s === "Personal" ? "b-per" : s === "Public" ? "b-pub" : "b-int";
      return `<span class="badge ${{cls}}">${{s}}</span>`;
    }};

    const esc = (s) => String(s ?? "").replace(/[&<>"']/g, m => ({{"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}}[m]));

    function init() {{
      const s = DICT.summary;
      document.getElementById("cnt-all").textContent = s.tables + s.views;
      document.getElementById("stats").innerHTML = [
        ["Schemas", s.schemas],
        ["Base Tables", s.tables],
        ["Views", s.views],
        ["Columns", s.columns],
        ["Foreign Keys", s.fks],
        ["Checks", s.checks],
      ].map(([l, v]) => `<div class="stat"><div class="stat-val">${{v}}</div><div class="stat-lbl">${{l}}</div></div>`).join("");

      const nav = document.getElementById("schema-nav");
      nav.innerHTML = DICT.schemas.map(sc =>
        `<button class="schema-btn" data-schema="${{sc.schema}}"><span>${{sc.schema}}</span><span class="muted">${{sc.tables.length}}</span></button>`
      ).join("");

      document.querySelectorAll("button.schema-btn[data-schema]").forEach(btn => {{
        btn.addEventListener("click", () => {{
          document.querySelectorAll("button.schema-btn[data-schema]").forEach(b => b.classList.remove("active"));
          btn.classList.add("active");
          activeSchema = btn.dataset.schema;
          render();
        }});
      }});

      document.querySelectorAll(".pill[data-key]").forEach(btn => {{
        btn.addEventListener("click", () => {{
          const k = btn.dataset.key;
          keyFilter = keyFilter === k ? null : k;
          document.querySelectorAll(".pill[data-key]").forEach(b => b.classList.toggle("active", b.dataset.key === keyFilter));
          render();
        }});
      }});

      document.getElementById("search").addEventListener("input", render);
      document.getElementById("sens-filter").addEventListener("change", render);
      document.getElementById("export-csv").addEventListener("click", exportCsv);
      document.getElementById("content").addEventListener("click", event => {{
        if (!(event.target instanceof Element)) return;
        const button = event.target.closest("button[data-inspect-table]");
        if (button) showTableDetail(button.dataset.inspectTable);
      }});
      const tableDialog = document.getElementById("table-detail");
      document.getElementById("close-table-detail").addEventListener("click", () => tableDialog.close());
      tableDialog.addEventListener("click", event => {{
        if (event.target === tableDialog) tableDialog.close();
      }});
      renderSchemaAnalytics();
      renderRuleCatalog();
      renderAnalyticsCatalog();
      render();
    }}

    function getBaseTables() {{
      return DICT.schemas.flatMap(sc => sc.tables.filter(t => t.kind === "BASE TABLE"));
    }}

    function renderSchemaAnalytics() {{
      const baseTables = getBaseTables();
      const baseColumns = baseTables.flatMap(t => t.columns);
      const allColumns = DICT.schemas.flatMap(sc => sc.tables.flatMap(t => t.columns));
      const requiredInputs = baseColumns.filter(c => !c.nullable && c.insertRequired).length;
      const dbSupplied = baseColumns.filter(c => !c.nullable && !c.insertRequired).length;
      const nullable = baseColumns.filter(c => c.nullable).length;
      const checks = baseTables.reduce((n, t) => n + t.checks.length, 0);
      const exclusions = baseTables.reduce((n, t) => n + t.exclusions.length, 0);
      const rlsTables = baseTables.filter(t => t.rls.includes("Enabled")).length;
      document.getElementById("schema-analytics").innerHTML = [
        ["Must-supply fields", requiredInputs],
        ["Database-supplied required", dbSupplied],
        ["Nullable table fields", nullable],
        ["Tables with RLS enabled", rlsTables],
        ["Checks + exclusions", checks + exclusions],
      ].map(([label, value]) => `<div class="stat"><div class="stat-val">${{value}}</div><div class="stat-lbl">${{label}}</div></div>`).join("");

      const sensitivity = {{}};
      for (const column of allColumns) sensitivity[column.sensitivity] = (sensitivity[column.sensitivity] || 0) + 1;
      const max = Math.max(1, ...Object.values(sensitivity));
      document.getElementById("sensitivity-chart").innerHTML =
        `<div class="muted" style="font-size:0.8rem; margin:4px 0;">Column sensitivity distribution (includes view columns)</div>` +
        Object.entries(sensitivity).sort((a, b) => b[1] - a[1]).map(([label, value]) =>
          `<div class="bar-row"><span>${{esc(label)}}</span><div class="bar-track"><div class="bar-fill" style="width:${{Math.round(value / max * 100)}}%"></div></div><span>${{value}}</span></div>`
        ).join("");

    }}

    function renderRuleCatalog() {{
      document.getElementById("rule-catalog").innerHTML = DICT.domainRules.map(rule => {{
        const isDocumented = rule.enforcement.toLowerCase().includes("documented policy only");
        return `<article class="rule-card">
          <h3>${{esc(rule.title)}}</h3>
          <p>${{esc(rule.rule)}}</p>
          <p><span class="badge ${{isDocumented ? "b-per" : "b-rls"}}">${{esc(rule.enforcement)}}</span></p>
          <p class="muted"><strong>Evidence:</strong> ${{esc(rule.evidence)}}</p>
        </article>`;
      }}).join("");
    }}

    function showTableDetail(fqName) {{
      const schema = DICT.schemas.find(item => item.tables.some(table => table.fqName === fqName));
      const table = schema?.tables.find(item => item.fqName === fqName);
      if (!schema || !table) return;

      document.getElementById("detail-name").textContent = table.name;
      document.getElementById("detail-description").textContent = schema.description;
      document.getElementById("detail-meta").innerHTML =
        `<span class="badge b-fk">${{esc(schema.schema.toUpperCase())}}</span>` +
        `<span class="badge ${{table.rls.includes("Enabled") ? "b-rls" : "b-int"}}">${{esc(table.rls)}}</span>` +
        `<span class="muted">${{esc(table.kind)}}</span>`;
      document.getElementById("detail-stats").innerHTML = [
        ["Records", "Not connected"],
        ["Columns", table.columns.length],
        ["Disk size", "Not live"],
        ["Indexes", table.indexes.length],
      ].map(([label, value]) => `<div class="stat"><div class="stat-val">${{esc(value)}}</div><div class="stat-lbl">${{esc(label)}}</div></div>`).join("");
      document.getElementById("detail-column-heading").textContent = `Columns (${{table.columns.length}})`;
      document.getElementById("detail-columns").innerHTML = table.columns.map(column => {{
        const keys = [];
        if (column.isPk) keys.push('<span class="badge b-pk">PK</span>');
        if (column.fkTarget) keys.push('<span class="badge b-fk">FK</span>');
        if (column.uniqueConstraints.length) keys.push('<span class="badge b-uq">' + (column.isUnique ? "UNIQUE" : "UQ part") + '</span>');
        if (column.generated) keys.push(esc(column.generated));
        return `<tr>
          <td><code>${{esc(column.name)}}</code></td>
          <td><code>${{esc(column.type)}}</code></td>
          <td>${{column.nullable ? "YES" : "NO"}}</td>
          <td>${{keys.join(" ") || "—"}}</td>
          <td>${{column.fkTarget ? `<code>${{esc(column.fkTarget)}}</code>` : "—"}}</td>
        </tr>`;
      }}).join("");
      document.getElementById("detail-foreign").innerHTML = table.foreignKeys.map(fk =>
        `<li><code>${{esc(fk.name)}}</code> · (${{fk.local.map(esc).join(", ")}}) → <code>${{esc(fk.target)}}</code> (${{fk.remote.map(esc).join(", ")}})</li>`
      ).join("") || "<li>No foreign keys declared.</li>";
      const indexes = table.indexes.map(index =>
        `<li><code>${{esc(index.name)}}</code> · ${{esc(index.type)}}${{index.unique ? " · UNIQUE" : ""}}${{index.nullsNotDistinct ? " NULLS NOT DISTINCT" : ""}} · (${{index.columns.map(esc).join(", ")}})${{index.predicate ? " WHERE " + esc(index.predicate) : ""}}</li>`
      );
      document.getElementById("detail-indexes").innerHTML = indexes.length ? indexes.join("") : "<li>No index metadata in this snapshot.</li>";
      const constraints = [
        ...table.checks.map(check => `CHECK: ${{check}}`),
        ...table.exclusions.map(exclusion => `EXCLUDE: ${{exclusion}}`),
      ].map(constraint => `<li><code>${{esc(constraint)}}</code></li>`);
      document.getElementById("detail-constraints").innerHTML = constraints.length ? constraints.join("") : "<li>No check or exclusion constraints in this snapshot.</li>";
      document.getElementById("table-detail").showModal();
    }}

    function renderAnalyticsCatalog() {{
      document.getElementById("analytics-views").innerHTML = DICT.analyticsViews.map(view => `
        <article class="analytics-card">
          <h3><code>${{esc(view.name)}}</code></h3>
          <p>${{esc(view.purpose)}}</p>
          <p class="muted"><strong>Measures:</strong> ${{esc(view.measure)}}</p>
        </article>
      `).join("");
      document.getElementById("analytics-queries").innerHTML = DICT.analyticsQueries.map((query, index) => `
        <article class="analytics-card query-card">
          <h3>${{esc(query.title)}}</h3>
          <p>${{esc(query.description)}}</p>
          <pre><code>${{esc(query.sql)}}</code></pre>
          <div class="query-actions">
            <button class="pill copy-query" data-query="${{index}}">Copy read-only SQL</button>
            <span class="query-status" id="query-status-${{index}}" aria-live="polite"></span>
          </div>
        </article>
      `).join("");
      document.querySelectorAll(".copy-query").forEach(button => {{
        button.addEventListener("click", async event => {{
          const index = Number(event.currentTarget.dataset.query);
          const status = document.getElementById(`query-status-${{index}}`);
          try {{
            await navigator.clipboard.writeText(DICT.analyticsQueries[index].sql);
            status.textContent = "Copied.";
          }} catch (error) {{
            status.textContent = `Copy failed: ${{error instanceof Error ? error.message : String(error)}}`;
          }}
        }});
      }});
    }}

    function getFiltered() {{
      const q = document.getElementById("search").value.trim().toLowerCase();
      const sens = document.getElementById("sens-filter").value;
      const out = [];
      for (const sc of DICT.schemas) {{
        if (activeSchema !== "ALL" && sc.schema !== activeSchema) continue;
        for (const tbl of sc.tables) {{
          for (const c of tbl.columns) {{
            if (sens !== "ALL" && c.sensitivity !== sens) continue;
            if (keyFilter === "PK" && !c.isPk) continue;
            if (keyFilter === "FK" && !c.fkTarget) continue;
            const row = {{ ...c, schema: sc.schema, table: tbl.name, fqName: tbl.fqName, kind: tbl.kind }};
            if (q) {{
              const haystack = [sc.schema, tbl.name, tbl.fqName, c.name, c.type, c.fkTarget,
                c.default, c.checkRule, c.sampleData, c.description].join(" ").toLowerCase();
              if (!haystack.includes(q)) continue;
            }}
            out.push(row);
          }}
        }}
      }}
      return out;
    }}

    function render() {{
      const list = getFiltered();
      document.getElementById("results-meta").textContent = `Showing ${{list.length}} of ${{DICT.summary.columns}} column definitions`;
      document.getElementById("content").innerHTML = list.map((c, index) => {{
        const keyParts = [];
        if (c.isPk) keyParts.push('<span class="badge b-pk">PK</span>');
        if (c.fkTarget) keyParts.push('<span class="badge b-fk">FK</span>');
        if (c.uniqueConstraints.length) keyParts.push(`<span class="badge b-uq" title="${{esc(c.uniqueConstraints.join("; "))}}">${{c.isUnique ? "UNIQUE" : "UQ part"}}</span>`);
        if (c.generated) keyParts.push(esc(c.generated));
        if (c.isIdentity) keyParts.push('<span class="badge b-int">IDENTITY</span>');
        return `<tr>
          <td>${{index + 1}}</td>
          <td><code>${{esc(c.schema)}}</code></td>
          <td><button class="table-link" type="button" data-inspect-table="${{esc(c.fqName)}}" aria-haspopup="dialog">${{esc(c.table)}}</button><div class="muted">${{esc(c.kind)}}</div></td>
          <td><code>${{esc(c.name)}}</code></td>
          <td><code>${{esc(c.type)}}</code></td>
          <td title="${{esc(c.nullableReason)}}">${{c.nullable ? "Yes" : "No"}}</td>
          <td><code>${{esc(c.default || "—")}}</code></td>
          <td>${{keyParts.join(" ") || "—"}}</td>
          <td class="reference">${{c.fkTarget ? `<code>${{esc(c.fkTarget)}}</code>` : "—"}}</td>
          <td>${{esc(c.deleteRule || "—")}}</td>
          <td class="rule">${{c.checkRule === "—" ? "—" : `<code>${{esc(c.checkRule)}}</code>`}}</td>
          <td class="sample"><code>${{esc(c.sampleData)}}</code></td>
          <td>${{esc(c.description)}}</td>
          <td>${{sensBadge(c.sensitivity)}}</td>
        </tr>`;
      }}).join("");
    }}

    function exportCsv() {{
      const list = getFiltered();
      const rows = [["schema", "table", "column", "data_type", "nullable", "default", "key", "references", "on_delete", "rule_check", "sample_data", "description", "sensitivity"]];
      for (const c of list) {{
        const key = [c.isPk ? "PK" : "", c.fkTarget ? "FK" : "", ...c.uniqueConstraints, c.isIdentity ? "IDENTITY" : "", c.generated].filter(Boolean).join(" ");
        rows.push([c.schema, c.table, c.name, c.type, c.nullable ? "YES" : "NO", c.default,
          key, c.fkTarget || "", c.deleteRule || "", c.checkRule, c.sampleData, c.description, c.sensitivity]);
      }}
      const csv = rows.map(r => r.map(v => `"${{String(v).replace(/"/g, '""')}}"`).join(",")).join("\\n");
      const blob = new Blob([csv], {{ type: "text/csv;charset=utf-8;" }});
      const a = document.createElement("a");
      a.href = URL.createObjectURL(blob);
      a.download = "talentra_data_dictionary.csv";
      a.click();
    }}

    init();
  </script>
</body>
</html>
"""


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    payload, md = build_dictionary()
    if args.check:
        for path, result in ((OUT_MD, md), (OUT_HTML, build_html(payload))):
            if path.read_text(encoding="utf8") != result:
                raise SystemExit(f"Stale {path.name}. Run python scripts/generate_data_dictionary.py")
        return
    with OUT_MD.open("w", encoding="utf-8", newline="\r\n") as markdown_file:
        markdown_file.write(md)
    with OUT_HTML.open("w", encoding="utf-8", newline="\r\n") as html_file:
        html_file.write(build_html(payload))
    s = payload["summary"]
    print(
        f"Generated {OUT_MD.relative_to(ROOT)} and {OUT_HTML.relative_to(ROOT)}: "
        f"{s['schemas']} schemas, {s['tables']} tables, {s['views']} views, {s['columns']} columns, {s['fks']} FKs"
    )


if __name__ == "__main__":
    main()
