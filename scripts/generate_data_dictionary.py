#!/usr/bin/env python3
"""Generate Talentra Markdown and Interactive HTML Data Dictionaries.

Reads checked-in schema metadata from docs/erd/talentra_chartdb.json and supplements it
with RLS / exclusion-constraint / comment details from docs/erd/talentra_schema.sql.
Outputs:
  - docs/data_dictionary.md
  - docs/data_dictionary.html
"""

from __future__ import annotations

import html
import json
import re
from collections import defaultdict
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
CHARTDB_JSON = ROOT / "docs" / "erd" / "talentra_chartdb.json"
SCHEMA_SQL = ROOT / "docs" / "erd" / "talentra_schema.sql"
OUT_MD = ROOT / "docs" / "data_dictionary.md"
OUT_HTML = ROOT / "docs" / "data_dictionary.html"
MIGRATIONS_DIR = ROOT / "migrations"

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
    "analytics": "Read-optimized reporting views and pre-aggregated pipeline/marketplace metrics.",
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
    "support",
    "community",
    "learning",
    "public",
]


def migration_ranges() -> tuple[str, str]:
    versions = sorted(
        re.match(r"(V\d+)__", path.name).group(1)
        for path in MIGRATIONS_DIR.glob("V[0-9][0-9][0-9]__*.sql")
        if re.match(r"(V\d+)__", path.name)
    )
    repository_range = f"{versions[0]} to {versions[-1]}" if versions else "unknown"

    schema_header = "\n".join(SCHEMA_SQL.read_text(encoding="utf-8").splitlines()[:3])
    match = re.search(r"migrations/(V\d+)\.\.(V\d+)", schema_header)
    snapshot_range = f"{match.group(1)} to {match.group(2)}" if match else "unknown"
    return snapshot_range, repository_range


def parse_schema_sql(sql_path: Path) -> tuple[dict[str, dict[str, bool]], dict[str, list[str]]]:
    """Extract RLS status and GiST exclusion constraints from talenta_schema.sql."""
    text = sql_path.read_text(encoding="utf-8")
    rls: dict[str, dict[str, bool]] = defaultdict(lambda: {"enable": False, "force": False})
    excl: dict[str, list[str]] = defaultdict(list)

    for m in re.finditer(
        r"ALTER\s+TABLE\s+([a-z_]+\.[a-z_]+)\s+ENABLE\s+ROW\s+LEVEL\s+SECURITY",
        text,
        re.IGNORECASE,
    ):
        rls[m.group(1).lower()]["enable"] = True

    for m in re.finditer(
        r"ALTER\s+TABLE\s+([a-z_]+\.[a-z_]+)\s+FORCE\s+ROW\s+LEVEL\s+SECURITY",
        text,
        re.IGNORECASE,
    ):
        rls[m.group(1).lower()]["force"] = True

    # Find EXCLUDE USING gist blocks inside CREATE TABLE
    for m in re.finditer(
        r"CREATE\s+TABLE\s+([a-z_]+\.[a-z_]+)\s*\((.*?)\)\s*;",
        text,
        re.IGNORECASE | re.DOTALL,
    ):
        tbl = m.group(1).lower()
        body = m.group(2)
        for ex in re.finditer(r"EXCLUDE\s+USING\s+gist\s*\(([^;]+)\)", body, re.IGNORECASE):
            excl[tbl].append(f"EXCLUDE USING gist ({' '.join(ex.group(1).split())})")

    return rls, excl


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
    elif base == "NUMERIC" and prec and str(prec) != "null":
        base = f"{base}({prec})"
    if col.get("is_array"):
        base = f"{base}[]"
    return base


def classify_sensitivity(schema: str, table: str, col_name: str) -> str:
    c = col_name.lower()
    t = table.lower()
    s = schema.lower()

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

    if not nullable:
        if is_pk:
            return "NO — Primary key; uniquely identifies every row."
        if fk_target:
            return f"NO — Required foreign key referencing `{fk_target}`."
        if c in ("created_at", "updated_at", "occurred_at", "recorded_at", "joined_at", "granted_at"):
            return "NO — Required system audit timestamp (defaults to `now()`)."
        if c.endswith("_key") or c.endswith("_code"):
            return "NO — Required controlled lookup/status code."
        if default:
            return f"NO — Required value (defaults to `{default}`)."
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
        return "Contact detail value; when the contact type is phone, policy requires E.164 format and the `+91` prefix for country `IN`. The current column has no phone-specific database validation."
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
    raw = json.loads(CHARTDB_JSON.read_text(encoding="utf-8"))
    meta = json.loads(raw[0]["metadata_json_to_import"])
    rls_map, excl_map = parse_schema_sql(SCHEMA_SQL)
    snapshot_range, repository_range = migration_ranges()

    view_names = {(v["schema"], v["view_name"]) for v in meta.get("views", [])}

    pk_map: dict[tuple[str, str], set[str]] = defaultdict(set)
    for pk in meta.get("pk_info", []):
        pk_map[(pk["schema"], pk["table"])].add(pk["column"])

    fk_map: dict[tuple[str, str, str], str] = {}
    for fk in meta.get("fk_info", []):
        fk_map[(fk["schema"], fk["table"], fk["column"])] = (
            f"{fk['reference_schema']}.{fk['reference_table']}({fk['reference_column']})"
        )

    uq_cols: dict[tuple[str, str], set[str]] = defaultdict(set)
    idx_by_table: dict[tuple[str, str], list[dict[str, Any]]] = defaultdict(list)
    for idx in meta.get("indexes", []):
        key = (idx["schema"], idx["table"])
        idx_by_table[key].append(idx)
        if idx.get("unique") and not str(idx.get("name", "")).endswith("_pkey"):
            uq_cols[key].add(idx["column"])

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
    total_fks = len(meta["fk_info"])

    structured_schemas: list[dict[str, Any]] = []
    md_lines: list[str] = [
        "# Talentra Database Data Dictionary",
        "",
        f"> Generated from checked-in ERD metadata and schema SQL (schema bundle: {snapshot_range}; repository migrations: {repository_range}).",
        "> This is a checked-in snapshot, not a live Neon introspection. Confirm the target branch migration ledger before relying on it.",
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
        f"| Indexes | {len(meta['indexes'])} |",
        f"| Check Constraints | {len(meta.get('check_constraints', []))} |",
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
        "- The current `identity.user_account` check validates generic E.164 syntax but does not check the country/prefix pair. `profile.candidate_contact.contact_value` is free text and has no phone-specific database validation. The India rule is documented policy, not yet a database-enforced constraint.",
        "- Nullable reasons and sensitivity labels are generated using column metadata and naming heuristics. They are present for each documented column, but a domain owner must review their meaning; generated annotations are not proof of policy compliance.",
        "",
        "## Schemas",
        "",
    ]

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
            if excls:
                md_lines.append(f"- **Exclusion Constraints:** `{'`; `'.join(excls)}`")
            if chks:
                md_lines.append(f"- **Table Checks ({len(chks)}):** `{'`; `'.join(chks[:4])}`" + (" ..." if len(chks) > 4 else ""))
            md_lines.extend(
                [
                    "",
                    "| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |",
                    "| --- | --- | --- | --- | --- | --- |",
                ]
            )

            table_cols_out = []
            for col in cols_by_table.get((s, t_name), []):
                c_name = col["name"]
                is_pk = c_name in pk_map.get((s, t_name), set())
                fk_target = fk_map.get((s, t_name, c_name))
                is_uq = c_name in uq_cols.get((s, t_name), set())
                dtype = format_data_type(col)
                null_reason = describe_nullability(col, is_pk, fk_target)
                sens = classify_sensitivity(s, t_name, c_name)
                desc = describe_column(s, t_name, col, is_pk, fk_target)

                tags: list[str] = []
                if is_pk:
                    tags.append("PK")
                if fk_target:
                    tags.append(f"FK -> `{fk_target}`")
                if is_uq:
                    tags.append("UNIQUE")
                if col.get("is_identity"):
                    tags.append("IDENTITY")
                if col.get("default"):
                    tags.append(f"DEFAULT `{col['default']}`")
                constraints_str = ", ".join(tags) if tags else "—"

                def esc_md(val: str) -> str:
                    return val.replace("|", "\\|").replace("\n", " ")

                md_lines.append(
                    f"| `{c_name}` | `{dtype}` | {esc_md(null_reason)} | {esc_md(constraints_str)} | {esc_md(desc)} | `{sens}` |"
                )

                table_cols_out.append(
                    {
                        "name": c_name,
                        "type": dtype,
                        "nullable": bool(col.get("nullable")),
                        "nullReason": null_reason,
                        "isPk": is_pk,
                        "fkTarget": fk_target,
                        "isUnique": is_uq,
                        "isIdentity": bool(col.get("is_identity")),
                        "default": col.get("default") or "",
                        "description": desc,
                        "sensitivity": sens,
                    }
                )

            md_lines.append("")
            schema_entry["tables"].append(
                {
                    "schema": s,
                    "name": t_name,
                    "fqName": fq,
                    "kind": kind,
                    "rls": rls_badge,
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
            "indexes": len(meta["indexes"]),
            "checks": len(meta.get("check_constraints", [])),
        },
        "snapshotRange": snapshot_range,
        "repositoryRange": repository_range,
        "schemas": structured_schemas,
    }
    return payload, "\n".join(md_lines)


def build_html(payload: dict[str, Any]) -> str:
    data_json = json.dumps(payload, ensure_ascii=False).replace("</", "<\\/")
    snapshot_range = html.escape(payload["snapshotRange"])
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
  </style>
</head>
<body>
  <div class="layout">
    <aside>
      <div style="font-weight:700; font-size:1.05rem; margin-bottom:4px;">Talentra Data Dictionary</div>
      <div class="muted" style="font-size:0.8rem; margin-bottom:14px;">PostgreSQL 18 · schema {snapshot_range}</div>
      <button class="schema-btn active" data-schema="ALL"><span>All Schemas</span><span id="cnt-all" class="muted"></span></button>
      <div id="schema-nav"></div>
    </aside>
    <main>
      <h1>Talentra Database Data Dictionary</h1>
      <div class="subtitle">Plain-English catalog of checked-in schema metadata: {snapshot_range}; repository migrations: {repository_range}. This is not a live Neon snapshot.</div>
      <div class="domain-rules"><strong>India phone rule:</strong> when the ISO country is <code>IN</code>, E.164 phone values must begin with <code>+91</code>. <strong>Current gap:</strong> the checked-in table constraint validates generic E.164 syntax but does not compare the country field with the prefix; candidate contact values are free text. Treat this as a documented rule until a reviewed migration and tests enforce it.</div>
      <div class="stats" id="stats"></div>
      <div class="controls">
        <input id="search" type="search" placeholder="Search table, column, FK target, or description (e.g. salary_min, idempotency_key, audit_event)..." />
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
      <div id="content"></div>
    </main>
  </div>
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

      document.querySelectorAll(".schema-btn").forEach(btn => {{
        btn.addEventListener("click", () => {{
          document.querySelectorAll(".schema-btn").forEach(b => b.classList.remove("active"));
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
      render();
    }}

    function getFiltered() {{
      const q = document.getElementById("search").value.trim().toLowerCase();
      const sens = document.getElementById("sens-filter").value;
      const out = [];
      for (const sc of DICT.schemas) {{
        if (activeSchema !== "ALL" && sc.schema !== activeSchema) continue;
        for (const tbl of sc.tables) {{
          const tableMatches = q && (tbl.fqName.toLowerCase().includes(q) || sc.description.toLowerCase().includes(q));
          const cols = tbl.columns.filter(c => {{
            if (sens !== "ALL" && c.sensitivity !== sens) return false;
            if (keyFilter === "PK" && !c.isPk) return false;
            if (keyFilter === "FK" && !c.fkTarget) return false;
            if (!q || tableMatches) return true;
            return c.name.toLowerCase().includes(q) || c.description.toLowerCase().includes(q) || (c.fkTarget || "").toLowerCase().includes(q) || c.type.toLowerCase().includes(q);
          }});
          if (cols.length) out.push({{ ...tbl, columns: cols }});
        }}
      }}
      return out;
    }}

    function render() {{
      const list = getFiltered();
      const colCount = list.reduce((a, t) => a + t.columns.length, 0);
      document.getElementById("results-meta").textContent = `Showing ${{list.length}} tables/views and ${{colCount}} columns`;
      document.getElementById("content").innerHTML = list.map(t => `
        <section class="table-card">
          <div class="table-head">
            <div class="table-title">${{esc(t.fqName)}} <span class="muted" style="font-weight:400; font-size:0.8rem;">(${{t.kind}})</span></div>
            <div class="table-meta">
              <span class="badge b-rls">${{esc(t.rls)}}</span>
              ${{t.exclusions.length ? `<span class="badge b-uq">GiST Exclusion</span>` : ""}}
              ${{t.checks.length ? `<span class="badge b-int">${{t.checks.length}} Checks</span>` : ""}}
            </div>
          </div>
          <table>
            <thead>
              <tr>
                <th>Column</th>
                <th>Type</th>
                <th>Nullable &amp; Reason</th>
                <th>Keys / Constraints</th>
                <th>Description</th>
                <th>Sensitivity</th>
              </tr>
            </thead>
            <tbody>
              ${{t.columns.map(c => `
                <tr>
                  <td><code>${{esc(c.name)}}</code></td>
                  <td><code>${{esc(c.type)}}</code></td>
                  <td>${{esc(c.nullReason)}}</td>
                  <td>
                    ${{c.isPk ? '<span class="badge b-pk">PK</span> ' : ''}}
                    ${{c.fkTarget ? `<span class="badge b-fk">FK → ${{esc(c.fkTarget)}}</span> ` : ''}}
                    ${{c.isUnique ? '<span class="badge b-uq">UNIQUE</span> ' : ''}}
                    ${{c.default ? `<span class="muted" style="font-size:0.78rem;">DEFAULT ${{esc(c.default)}}</span>` : ''}}
                    ${{!c.isPk && !c.fkTarget && !c.isUnique && !c.default ? '<span class="muted">—</span>' : ''}}
                  </td>
                  <td>${{esc(c.description)}}</td>
                  <td>${{sensBadge(c.sensitivity)}}</td>
                </tr>
              `).join("")}}
            </tbody>
          </table>
        </section>
      `).join("");
    }}

    function exportCsv() {{
      const list = getFiltered();
      const rows = [["table", "column", "type", "nullable", "null_reason", "pk", "fk_target", "unique", "default", "description", "sensitivity"]];
      for (const t of list) {{
        for (const c of t.columns) {{
          rows.push([t.fqName, c.name, c.type, c.nullable ? "YES" : "NO", c.nullReason, c.isPk, c.fkTarget || "", c.isUnique, c.default, c.description, c.sensitivity]);
        }}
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
    payload, md = build_dictionary()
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
