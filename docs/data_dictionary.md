# Talentra Database Data Dictionary

> Generated from checked-in ERD metadata and schema SQL (schema bundle: V001 to V019; repository migrations: V001 to V021).
> This is a checked-in snapshot, not a live Neon introspection. Confirm the target branch migration ledger before relying on it.

## Overview

| Metric | Count |
| --- | ---: |
| Schemas | 18 |
| Base Tables | 91 |
| Views | 4 |
| Columns | 835 |
| Foreign Keys | 335 |
| Indexes | 363 |
| Check Constraints | 81 |

### Sensitivity / PII Legend

- **`Public`**: Safe reference data or intentionally public catalog/job listing attributes.
- **`Internal`**: Operational identifiers, status keys, and workspace metadata.
- **`Personal`**: Personally identifiable information (PII) such as emails, phone numbers, names, profiles, and user IDs.
- **`Sensitive`**: High-sensitivity data (auth subjects, source IPs, compensation, wallet/payment amounts, secrets/tokens, error payloads).

## Domain Rules and Review Notes

- Phone numbers are stored as E.164 values, including the international dialing prefix. When `phone_country_code` is `IN` (ISO 3166-1 alpha-2), `phone_e164` must start with `+91`; store `IN` in the country field, not `91` or `+91`. Do not apply the India prefix rule to users whose country is not `IN`.
- The current `identity.user_account` check validates generic E.164 syntax but does not check the country/prefix pair. `profile.candidate_contact.contact_value` is free text and has no phone-specific database validation. The India rule is documented policy, not yet a database-enforced constraint.
- Nullable reasons and sensitivity labels are generated using column metadata and naming heuristics. They are present for each documented column, but a domain owner must review their meaning; generated annotations are not proof of policy compliance.

## Rules and Analytics

### Required attributes

`NOT NULL` columns are required in stored rows. A column is listed as **Must supply** only when it is `NOT NULL` and has no database default or identity generation; **Database supplies** fields can be omitted from an INSERT. Nullable fields are optional. These rules describe the checked-in schema snapshot, not validation of live records.

### Domain rule catalog

| Rule | Invariant | Enforcement | Evidence |
| --- | --- | --- | --- |
| Canonical person-owned candidate profile | A user has at most one canonical candidate profile; university and employer data stays tenant-owned. | Database constraint and tenant model | profile.candidate_profile.user_account_id UNIQUE; tenant_id-scoped workspace tables |
| One canonical application per hiring relationship | Applications belong to the job-owning tenant. University visibility uses explicit candidate-approved grants, not duplicate application rows. | Foreign keys, uniqueness, RLS, and workflow policy | recruitment.application; application_visibility_grant; migrations V002-V003, V015 |
| Recruiter job scope | Recruiter access to job and candidate pipeline data requires an active assignment to that job. | RLS policy plus backend authorization | recruitment.job_team_member; migrations V007, V009 |
| Consultant candidate access | Candidate submissions require an accepted sourcing engagement; candidate blocks must deny access. | Workflow trigger, grants, and backend policy | sourcing.consultant_engagement; sourcing.sourced_candidate; migrations V009, V011 |
| Gig capacity and worker conflicts | Acceptances lock the request and update capacity atomically; an assigned worker cannot have overlapping active time windows. | Workflow function and GiST exclusion constraint | gig.accept_gig_application(); gig.gig_assignment; migrations V004, V017, V020 |
| Wallet history and idempotency | Wallet changes use idempotency keys and append-only ledger entries; corrections use compensating entries. | Transactional function and least-privilege grants | billing.wallet_ledger_entry; billing.debit_wallet(); migrations V005, V010, V016 |
| Subscription periods do not overlap | Active subscription periods for a licence are prevented from overlapping. | GiST exclusion constraint | licensing.subscription_period; migration V005 |
| Campus records stay tenant-scoped | Campus departments, programs, batches, placement drives, and eligibility rows are scoped to a university tenant. | Tenant foreign keys and RLS policies | campus schema; migration V021 |
| India phone format | For country code IN, phone values must use E.164 with the +91 dialing prefix. IN is the ISO country code, not the dialing prefix. | Documented policy only; country-to-prefix match is not enforced by the current DDL | identity.user_account.phone_country_code, phone_e164; profile.candidate_contact.contact_value |

### Analytics

The interactive HTML computes schema-level requiredness, nullability, sensitivity, and constraint coverage from this static metadata. It does not connect to a database or calculate live business totals. Copy the read-only SQL examples in the HTML and run them against a database to analyze its current rows; query results remain subject to the caller's RLS and grants.

| View | Purpose | Measures |
| --- | --- | --- |
| `analytics.v_job_funnel` | Application volume and shortlist, interview, offer, and join counts by tenant and job. | `total_applications, shortlisted, interviews, offers, joined` |
| `analytics.v_application_pipeline` | Application counts by job and status, with first and latest submission timestamps. | `application_count, first_application_at, latest_application_at` |
| `analytics.v_gig_request_capacity` | Gig request state, time window, capacity, accepted workers, and remaining capacity. | `capacity, accepted_count, remaining_capacity` |

> **Snapshot coverage:** required-attribute details come from schema bundle V001 to V019; repository migrations currently run through V001 to V021. Refresh the ERD snapshot before treating objects added after the bundle as covered.

## Schemas

- [`master`](#schema-master) — Global reference catalogs: lookup values, translations, currencies, countries, and canonical skills. (6 tables)
- [`identity`](#schema-identity) — Global person/user accounts and external OIDC/IdP authentication subject mappings. (3 tables)
- [`security`](#schema-security) — Platform-wide role definitions, break-glass admin grants, immutable audit trail, and error logs. (5 tables)
- [`tenant`](#schema-tenant) — Multi-tenant workspaces (employer, university, agency, platform) and user memberships/roles. (3 tables)
- [`organisation`](#schema-organisation) — Legal entities, locations, identifiers, and sub-organisation memberships within a tenant. (5 tables)
- [`profile`](#schema-profile) — Person-owned canonical candidate profile, contacts, education, experience, skills, visibility grants, and org blocks. (17 tables, 1 views)
- [`recruitment`](#schema-recruitment) — Tenant-owned job requisitions, screening questionnaires, canonical applications, recruiter team assignments, and university visibility grants. (14 tables)
- [`sourcing`](#schema-sourcing) — External/agency consultant sourcing engagements and candidate submissions. (4 tables)
- [`gig`](#schema-gig) — Separate gig marketplace: worker profiles, availability slots, service offerings, requests, applications, and conflict-free assignments. (9 tables)
- [`billing`](#schema-billing) — Commercial wallet ledgers (append-only), idempotent transactions, invoices, payments, and subscriptions. (6 tables)
- [`licensing`](#schema-licensing) — Tenant feature entitlements, seat allocations, and registered device limits. (5 tables)
- [`communication`](#schema-communication) — Notification templates, user preferences, outbox messages, and delivery tracking. (2 tables)
- [`integration`](#schema-integration) — External webhook endpoints, inbound/outbound sync jobs, and API integration logs. (5 tables)
- [`analytics`](#schema-analytics) — Read-optimized reporting views and pre-aggregated pipeline/marketplace metrics. (0 tables, 3 views)
- [`support`](#schema-support) — Customer support tickets, messages, and escalation metadata. (2 tables)
- [`community`](#schema-community) — Community forums, posts, reactions, and peer engagement. (2 tables)
- [`learning`](#schema-learning) — Learning courses, enrollments, assessments, and micro-credentials. (2 tables)
- [`public`](#schema-public) — Migration ledger (tal_schema_migration) tracking applied immutable SQL versions and SHA-256 checksums. (1 tables)

---

## Schema `master`

Global reference catalogs: lookup values, translations, currencies, countries, and canonical skills.

### `master.country` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `country_code` | `CHAR(2)` | NO — Primary key; uniquely identifies every row. | PK | ISO 3166-1 alpha-2 two-letter country code. | `Public` |
| `country_name` | `VARCHAR(150)` | NO — Mandatory business field. | — | Stores country name for `country`. | `Public` |
| `default_currency_code` | `CHAR(3)` | YES — Optional relationship to `master.currency(currency_code)`. | FK -> `master.currency(currency_code)` | Foreign key linking `default currency code` to `master.currency(currency_code)`. | `Public` |
| `is_active` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag indicating whether this record is currently active for selection. | `Public` |

### `master.currency` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((minor_unit >= 0) AND (minor_unit <= 4))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `currency_code` | `CHAR(3)` | NO — Primary key; uniquely identifies every row. | PK | ISO 4217 three-letter currency code. | `Public` |
| `currency_name` | `VARCHAR(100)` | NO — Mandatory business field. | — | Stores currency name for `currency`. | `Public` |
| `minor_unit` | `SMALLINT` | NO — Required value (defaults to `2`). | DEFAULT `2` | Stores minor unit for `currency`. | `Public` |
| `is_active` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag indicating whether this record is currently active for selection. | `Public` |

### `master.lookup_translation` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `lookup_key` | `TEXT` | NO — Primary key; uniquely identifies every row. | PK, FK -> `master.lookup_value(lookup_key)` | Canonical composite lookup identifier (`<domain_code>.<code>`). | `Public` |
| `language_code` | `VARCHAR(15)` | NO — Required controlled lookup/status code. | — | Stores language code for `lookup translation`. | `Public` |
| `display_name` | `VARCHAR(150)` | NO — Mandatory business field. | — | Stores display name for `lookup translation`. | `Personal` |
| `description` | `VARCHAR(500)` | YES — Optional descriptive or supplemental detail. | — | Stores description for `lookup translation`. | `Public` |

### `master.lookup_value` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `(lookup_key = (((domain_code)::text || '.'::text) || (code)::text))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `lookup_key` | `TEXT` | NO — Primary key; uniquely identifies every row. | PK | Canonical composite lookup identifier (`<domain_code>.<code>`). | `Public` |
| `domain_code` | `VARCHAR(60)` | NO — Required controlled lookup/status code. | UNIQUE | Stores domain code for `lookup value`. | `Public` |
| `code` | `VARCHAR(80)` | NO — Mandatory business field. | UNIQUE | Stores code for `lookup value`. | `Public` |
| `sort_order` | `INTEGER` | NO — Required value (defaults to `0`). | DEFAULT `0` | Stores sort order for `lookup value`. | `Public` |
| `is_active` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag indicating whether this record is currently active for selection. | `Public` |

### `master.skill` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `master.skill`. | `Public` |
| `skill_code` | `VARCHAR(80)` | NO — Required controlled lookup/status code. | UNIQUE | Stores skill code for `skill`. | `Public` |
| `canonical_name` | `VARCHAR(150)` | NO — Mandatory business field. | — | Stores canonical name for `skill`. | `Public` |
| `category_code` | `VARCHAR(50)` | YES — Optional field; omitted when not applicable. | — | Stores category code for `skill`. | `Public` |
| `is_active` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag indicating whether this record is currently active for selection. | `Public` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Public` |

### `master.skill_alias` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `master.skill_alias`. | `Public` |
| `skill_id` | `UUID` | NO — Required foreign key referencing `master.skill(id)`. | FK -> `master.skill(id)`, UNIQUE | Foreign key linking `skill id` to `master.skill(id)`. | `Public` |
| `alias_text` | `VARCHAR(150)` | NO — Mandatory business field. | UNIQUE | Stores alias text for `skill alias`. | `Public` |
| `language_code` | `VARCHAR(15)` | NO — Required controlled lookup/status code. | UNIQUE, DEFAULT `'en'::character varying` | Stores language code for `skill alias`. | `Public` |

---

## Schema `identity`

Global person/user accounts and external OIDC/IdP authentication subject mappings.

### `identity.consent_record` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((revoked_at IS NULL) OR (revoked_at >= captured_at))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `identity.consent_record`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `purpose_code` | `VARCHAR(100)` | NO — Required controlled lookup/status code. | — | Stores purpose code for `consent record`. | `Internal` |
| `jurisdiction_country_code` | `CHAR(2)` | YES — Optional relationship to `master.country(country_code)`. | FK -> `master.country(country_code)` | Foreign key linking `jurisdiction country code` to `master.country(country_code)`. | `Internal` |
| `policy_version` | `VARCHAR(80)` | NO — Mandatory business field. | — | Stores policy version for `consent record`. | `Internal` |
| `consented` | `BOOLEAN` | NO — Mandatory business field. | — | Stores consented for `consent record`. | `Internal` |
| `captured_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when captured occurred. | `Internal` |
| `revoked_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when revoked occurred. | `Internal` |
| `capture_channel` | `VARCHAR(80)` | YES — Optional field; omitted when not applicable. | — | Stores capture channel for `consent record`. | `Internal` |
| `evidence_reference` | `VARCHAR(180)` | YES — Optional field; omitted when not applicable. | — | Stores evidence reference for `consent record`. | `Internal` |
| `metadata` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `identity.identity_verification` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `identity.identity_verification`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `provider_code` | `VARCHAR(80)` | NO — Required controlled lookup/status code. | UNIQUE | Stores provider code for `identity verification`. | `Internal` |
| `verification_type` | `VARCHAR(80)` | NO — Mandatory business field. | — | Stores verification type for `identity verification`. | `Internal` |
| `provider_subject_token` | `VARCHAR(255)` | NO — Mandatory business field. | UNIQUE | Stores provider subject token for `identity verification`. | `Sensitive` |
| `verification_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `verification status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `verified_at` | `TIMESTAMPTZ` | YES — Event timestamp; `NULL` until the milestone occurs. | — | UTC timestamp recording when verified occurred. | `Internal` |
| `expires_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when expires occurred. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `metadata` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `identity.user_account` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (3):** `((email IS NULL) OR ((email)::text = lower((email)::text)))`; `((phone_e164 IS NULL) OR ((phone_e164)::text ~ '^\+[1-9][0-9]{7,14}$'::text))`; `((external_auth_issuer IS NULL) = (external_auth_subject IS NULL))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `identity.user_account`. | `Internal` |
| `external_auth_issuer` | `VARCHAR(200)` | YES — Populated only when linked to an external IdP or third-party integration. | UNIQUE | OIDC/IdP issuer URL (`iss` claim) for federated authentication. | `Internal` |
| `external_auth_subject` | `VARCHAR(255)` | YES — Populated only when linked to an external IdP or third-party integration. | UNIQUE | OIDC/IdP subject identifier (`sub` claim) mapped to this user account. | `Sensitive` |
| `email` | `VARCHAR(254)` | YES — Optional contact channel; user may authenticate with only one verified identifier. | UNIQUE | Normalized lowercase email address. | `Personal` |
| `phone_e164` | `VARCHAR(16)` | YES — Optional contact channel; user may authenticate with only one verified identifier. | UNIQUE | Phone number in E.164 international format (`+<country><number>`); when the associated country is `IN`, policy requires the `+91` prefix. | `Personal` |
| `phone_country_code` | `CHAR(2)` | YES — Optional contact channel; user may authenticate with only one verified identifier. | — | ISO 3166-1 alpha-2 country code associated with the phone number (for India use `IN`; the phone number itself uses the `+91` dialing prefix). | `Personal` |
| `preferred_language` | `VARCHAR(15)` | NO — Required value (defaults to `'en'::character varying`). | DEFAULT `'en'::character varying` | Stores preferred language for `user account`. | `Internal` |
| `account_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'account_status.active'::text` | Foreign key linking `account status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `email_verified_at` | `TIMESTAMPTZ` | YES — Event timestamp; `NULL` until the milestone occurs. | — | UTC timestamp recording when email verified occurred. | `Personal` |
| `phone_verified_at` | `TIMESTAMPTZ` | YES — Event timestamp; `NULL` until the milestone occurs. | — | UTC timestamp recording when phone verified occurred. | `Personal` |
| `last_login_at` | `TIMESTAMPTZ` | YES — Event timestamp; `NULL` until the milestone occurs. | — | UTC timestamp recording when last login occurred. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |
| `updated_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that last modified this record (`NULL` if system-generated). | `Personal` |
| `deleted_at` | `TIMESTAMPTZ` | YES — Soft-delete timestamp; `NULL` while the record is active. | — | UTC soft-delete timestamp; non-null indicates logical deletion. | `Internal` |

---

## Schema `security`

Platform-wide role definitions, break-glass admin grants, immutable audit trail, and error logs.

### `security.audit_event` (BASE TABLE)

- **Security:** RLS: Enabled + Forced

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `security.audit_event`. | `Internal` |
| `occurred_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `actor_user_id` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | Foreign key linking `actor user id` to `identity.user_account(id)`. | `Personal` |
| `tenant_id` | `UUID` | YES — `NULL` for platform-wide/global records not owned by a single tenant. | — | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `action_code` | `VARCHAR(80)` | NO — Required controlled lookup/status code. | — | Stores action code for `audit event`. | `Internal` |
| `resource_type` | `VARCHAR(80)` | NO — Mandatory business field. | — | Stores resource type for `audit event`. | `Internal` |
| `resource_id` | `UUID` | YES — Optional field; omitted when not applicable. | — | Stores resource id for `audit event`. | `Internal` |
| `outcome_code` | `VARCHAR(30)` | NO — Required controlled lookup/status code. | DEFAULT `'success'::character varying` | Stores outcome code for `audit event`. | `Internal` |
| `request_id` | `VARCHAR(100)` | YES — Optional field; omitted when not applicable. | — | HTTP/backend request identifier tying database events to API logs. | `Internal` |
| `source_ip` | `INET` | YES — Optional field; omitted when not applicable. | — | Stores source ip for `audit event`. | `Sensitive` |
| `user_agent` | `VARCHAR(500)` | YES — Optional field; omitted when not applicable. | — | Stores user agent for `audit event`. | `Personal` |
| `metadata` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Structured JSONB extension payload for non-indexed attributes. | `Sensitive` |

### `security.error_event` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `security.error_event`. | `Internal` |
| `occurred_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `correlation_id` | `VARCHAR(100)` | YES — Optional field; omitted when not applicable. | — | Distributed request/trace correlation identifier for observability. | `Internal` |
| `service_name` | `VARCHAR(100)` | NO — Mandatory business field. | — | Stores service name for `error event`. | `Internal` |
| `error_code` | `VARCHAR(100)` | NO — Required controlled lookup/status code. | — | Stores error code for `error event`. | `Internal` |
| `severity_code` | `VARCHAR(20)` | NO — Required controlled lookup/status code. | — | Stores severity code for `error event`. | `Internal` |
| `message` | `VARCHAR(1000)` | NO — Mandatory business field. | — | Stores message for `error event`. | `Sensitive` |
| `metadata` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Structured JSONB extension payload for non-indexed attributes. | `Sensitive` |

### `security.platform_access_session` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (2):** `(expires_at > started_at)`; `((ended_at IS NULL) OR (ended_at >= started_at))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `security.platform_access_session`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `reason` | `VARCHAR(500)` | NO — Mandatory business field. | — | Stores reason for `platform access session`. | `Sensitive` |
| `request_id` | `VARCHAR(100)` | YES — Optional field; omitted when not applicable. | — | HTTP/backend request identifier tying database events to API logs. | `Internal` |
| `started_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when started occurred. | `Internal` |
| `expires_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `(now() + '00:30:00'::interval)`). | DEFAULT `(now() + '00:30:00'::interval)` | UTC timestamp recording when expires occurred. | `Internal` |
| `ended_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when ended occurred. | `Internal` |

### `security.platform_role_grant` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((revoked_at IS NULL) OR (revoked_at >= granted_at))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `security.platform_role_grant`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `role_definition_id` | `UUID` | NO — Required foreign key referencing `security.role_definition(id)`. | FK -> `security.role_definition(id)`, UNIQUE | Foreign key linking `role definition id` to `security.role_definition(id)`. | `Internal` |
| `granted_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when granted occurred. | `Internal` |
| `granted_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | Foreign key linking `granted by` to `identity.user_account(id)`. | `Personal` |
| `revoked_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when revoked occurred. | `Internal` |

### `security.role_definition` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((scope_code)::text = ANY ((ARRAY['platform'::character varying, 'tenant'::character varying, 'organisation'::character varying, 'resource'::character varying, 'self'::character varying])::text[]))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `security.role_definition`. | `Internal` |
| `role_code` | `VARCHAR(60)` | NO — Required controlled lookup/status code. | UNIQUE | Stores role code for `role definition`. | `Internal` |
| `role_name` | `VARCHAR(120)` | NO — Mandatory business field. | — | Stores role name for `role definition`. | `Internal` |
| `scope_code` | `VARCHAR(30)` | NO — Required controlled lookup/status code. | — | Stores scope code for `role definition`. | `Internal` |
| `description` | `VARCHAR(500)` | YES — Optional descriptive or supplemental detail. | — | Stores description for `role definition`. | `Internal` |
| `is_active` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag indicating whether this record is currently active for selection. | `Internal` |

---

## Schema `tenant`

Multi-tenant workspaces (employer, university, agency, platform) and user memberships/roles.

### `tenant.tenant` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `tenant.tenant`. | `Internal` |
| `tenant_code` | `VARCHAR(60)` | NO — Required controlled lookup/status code. | UNIQUE | Stores tenant code for `tenant`. | `Internal` |
| `tenant_name` | `VARCHAR(180)` | NO — Mandatory business field. | — | Stores tenant name for `tenant`. | `Internal` |
| `tenant_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `tenant type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `tenant_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'tenant_status.active'::text` | Foreign key linking `tenant status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `default_language` | `VARCHAR(15)` | NO — Required value (defaults to `'en'::character varying`). | DEFAULT `'en'::character varying` | Stores default language for `tenant`. | `Internal` |
| `default_country_code` | `CHAR(2)` | YES — Optional relationship to `master.country(country_code)`. | FK -> `master.country(country_code)` | Foreign key linking `default country code` to `master.country(country_code)`. | `Internal` |
| `branding` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Stores branding for `tenant`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |
| `updated_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that last modified this record (`NULL` if system-generated). | `Personal` |
| `deleted_at` | `TIMESTAMPTZ` | YES — Soft-delete timestamp; `NULL` while the record is active. | — | UTC soft-delete timestamp; non-null indicates logical deletion. | `Internal` |

### `tenant.tenant_membership` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((ended_at IS NULL) OR (ended_at >= joined_at))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `tenant.tenant_membership`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant(id)`. | FK -> `tenant.tenant(id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `membership_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'membership_status.active'::text` | Foreign key linking `membership status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `joined_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when joined occurred. | `Internal` |
| `ended_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when ended occurred. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |
| `updated_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that last modified this record (`NULL` if system-generated). | `Personal` |

### `tenant.tenant_role_grant` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((revoked_at IS NULL) OR (revoked_at >= granted_at))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `tenant.tenant_role_grant`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `role_definition_id` | `UUID` | NO — Required foreign key referencing `security.role_definition(id)`. | FK -> `security.role_definition(id)`, UNIQUE | Foreign key linking `role definition id` to `security.role_definition(id)`. | `Internal` |
| `granted_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when granted occurred. | `Internal` |
| `granted_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | Foreign key linking `granted by` to `identity.user_account(id)`. | `Personal` |
| `revoked_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when revoked occurred. | `Internal` |

---

## Schema `organisation`

Legal entities, locations, identifiers, and sub-organisation memberships within a tenant.

### `organisation.organisation` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `organisation.organisation`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(tenant_id)`. | FK -> `organisation.organisation(tenant_id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `parent_organisation_id` | `UUID` | YES — Optional relationship to `organisation.organisation(tenant_id)`. | FK -> `organisation.organisation(tenant_id)` | Foreign key linking `parent organisation id` to `organisation.organisation(tenant_id)`. | `Internal` |
| `organisation_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `organisation type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `legal_name` | `VARCHAR(200)` | NO — Mandatory business field. | — | Stores legal name for `organisation`. | `Public` |
| `display_name` | `VARCHAR(180)` | NO — Mandatory business field. | — | Stores display name for `organisation`. | `Public` |
| `website_url` | `VARCHAR(500)` | YES — Optional field; omitted when not applicable. | — | Stores website url for `organisation`. | `Internal` |
| `registration_country_code` | `CHAR(2)` | YES — Optional relationship to `master.country(country_code)`. | FK -> `master.country(country_code)` | Foreign key linking `registration country code` to `master.country(country_code)`. | `Internal` |
| `verification_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'verification_status.pending'::text` | Foreign key linking `verification status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `is_client` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Boolean flag controlling or indicating whether is client. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |
| `updated_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that last modified this record (`NULL` if system-generated). | `Personal` |
| `deleted_at` | `TIMESTAMPTZ` | YES — Soft-delete timestamp; `NULL` while the record is active. | — | UTC soft-delete timestamp; non-null indicates logical deletion. | `Internal` |

### `organisation.organisation_identifier` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `organisation.organisation_identifier`. | `Internal` |
| `organisation_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(id)`. | FK -> `organisation.organisation(id)` | Reference to the employer, university, or agency organisation. | `Internal` |
| `country_code` | `CHAR(2)` | NO — Required foreign key referencing `master.country(country_code)`. | FK -> `master.country(country_code)`, UNIQUE | ISO 3166-1 alpha-2 two-letter country code. | `Internal` |
| `identifier_type_code` | `VARCHAR(40)` | NO — Required controlled lookup/status code. | UNIQUE | Stores identifier type code for `organisation identifier`. | `Internal` |
| `identifier_value_token` | `VARCHAR(255)` | NO — Mandatory business field. | UNIQUE | Stores identifier value token for `organisation identifier`. | `Sensitive` |
| `verification_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'verification_status.pending'::text` | Foreign key linking `verification status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `verified_at` | `TIMESTAMPTZ` | YES — Event timestamp; `NULL` until the milestone occurs. | — | UTC timestamp recording when verified occurred. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `organisation.organisation_location` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `((latitude IS NULL) OR ((latitude >= ('-90'::integer)::numeric) AND (latitude <= (90)::numeric)))`; `((longitude IS NULL) OR ((longitude >= ('-180'::integer)::numeric) AND (longitude <= (180)::numeric)))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `organisation.organisation_location`. | `Internal` |
| `organisation_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(id)`. | FK -> `organisation.organisation(id)` | Reference to the employer, university, or agency organisation. | `Internal` |
| `location_name` | `VARCHAR(150)` | YES — Optional field; omitted when not applicable. | — | Stores location name for `organisation location`. | `Internal` |
| `address_line_1` | `VARCHAR(200)` | YES — Optional field; omitted when not applicable. | — | Stores address line 1 for `organisation location`. | `Personal` |
| `address_line_2` | `VARCHAR(200)` | YES — Optional descriptive or supplemental detail. | — | Stores address line 2 for `organisation location`. | `Personal` |
| `city_name` | `VARCHAR(120)` | YES — Optional field; omitted when not applicable. | — | Stores city name for `organisation location`. | `Public` |
| `region_name` | `VARCHAR(120)` | YES — Optional field; omitted when not applicable. | — | Stores region name for `organisation location`. | `Internal` |
| `postal_code` | `VARCHAR(30)` | YES — Optional field; omitted when not applicable. | — | Stores postal code for `organisation location`. | `Personal` |
| `country_code` | `CHAR(2)` | NO — Required foreign key referencing `master.country(country_code)`. | FK -> `master.country(country_code)` | ISO 3166-1 alpha-2 two-letter country code. | `Internal` |
| `time_zone` | `VARCHAR(80)` | YES — Optional field; omitted when not applicable. | — | Stores time zone for `organisation location`. | `Internal` |
| `latitude` | `NUMERIC({'precision': 9, 'scale': 6})` | YES — Optional field; omitted when not applicable. | — | Stores latitude for `organisation location`. | `Personal` |
| `longitude` | `NUMERIC({'precision': 9, 'scale': 6})` | YES — Optional field; omitted when not applicable. | — | Stores longitude for `organisation location`. | `Personal` |
| `is_primary` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Boolean flag controlling or indicating whether is primary. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `organisation.organisation_membership` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `organisation.organisation_membership`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `organisation_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(tenant_id)`. | FK -> `organisation.organisation(tenant_id)`, UNIQUE | Reference to the employer, university, or agency organisation. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `organisation_role_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `organisation role key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `membership_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'membership_status.active'::text` | Foreign key linking `membership status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |
| `updated_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that last modified this record (`NULL` if system-generated). | `Personal` |

### `organisation.verification_event` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `organisation.verification_event`. | `Internal` |
| `organisation_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(id)`. | FK -> `organisation.organisation(id)` | Reference to the employer, university, or agency organisation. | `Internal` |
| `provider_code` | `VARCHAR(80)` | NO — Required controlled lookup/status code. | — | Stores provider code for `verification event`. | `Internal` |
| `verification_type` | `VARCHAR(80)` | NO — Mandatory business field. | — | Stores verification type for `verification event`. | `Internal` |
| `provider_reference_token` | `VARCHAR(255)` | NO — Mandatory business field. | — | Stores provider reference token for `verification event`. | `Sensitive` |
| `verification_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `verification status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `checked_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when checked occurred. | `Internal` |
| `expires_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when expires occurred. | `Internal` |
| `metadata` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

---

## Schema `profile`

Person-owned canonical candidate profile, contacts, education, experience, skills, visibility grants, and org blocks.

### `profile.blocked_party` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `(num_nonnulls(blocked_user_account_id, blocked_organisation_id) = 1)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.blocked_party`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)`, UNIQUE | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `blocked_user_account_id` | `UUID` | YES — Optional relationship to `identity.user_account(id)`. | FK -> `identity.user_account(id)`, UNIQUE | Foreign key linking `blocked user account id` to `identity.user_account(id)`. | `Sensitive` |
| `blocked_organisation_id` | `UUID` | YES — Optional relationship to `organisation.organisation(id)`. | FK -> `organisation.organisation(id)`, UNIQUE | Foreign key linking `blocked organisation id` to `organisation.organisation(id)`. | `Sensitive` |
| `block_reason_key` | `TEXT` | YES — Optional relationship to `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `block reason key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |
| `revoked_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when revoked occurred. | `Internal` |

### `profile.candidate_access_grant` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (2):** `((expires_at IS NULL) OR (expires_at > granted_at))`; `((revoked_at IS NULL) OR (revoked_at >= granted_at))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.candidate_access_grant`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)`, UNIQUE | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant(id)`. | FK -> `tenant.tenant(id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `purpose_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, UNIQUE | Foreign key linking `purpose key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `granted_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when granted occurred. | `Internal` |
| `expires_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when expires occurred. | `Internal` |
| `revoked_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when revoked occurred. | `Internal` |
| `granted_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | Foreign key linking `granted by` to `identity.user_account(id)`. | `Personal` |

### `profile.candidate_activity_event` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `profile.candidate_activity_event`. | `Internal` |
| `candidate_profile_id` | `UUID` | YES — Optional relationship to `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `user_account_id` | `UUID` | YES — Optional relationship to `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `activity_code` | `VARCHAR(80)` | NO — Required controlled lookup/status code. | — | Stores activity code for `candidate activity event`. | `Internal` |
| `occurred_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `metadata` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `profile.candidate_contact` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.candidate_contact`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `contact_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `contact type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `contact_value` | `VARCHAR(254)` | NO — Mandatory business field. | — | Contact detail value; when the contact type is phone, policy requires E.164 format and the `+91` prefix for country `IN`. The current column has no phone-specific database validation. | `Internal` |
| `is_primary` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Boolean flag controlling or indicating whether is primary. | `Internal` |
| `is_verified` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Boolean flag controlling or indicating whether is verified. | `Internal` |
| `visibility_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'visibility.private'::text` | Foreign key linking `visibility key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_education` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((end_month IS NULL) OR (start_month IS NULL) OR (end_month >= start_month))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.candidate_education`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `institution_name` | `VARCHAR(200)` | NO — Mandatory business field. | — | Stores institution name for `candidate education`. | `Internal` |
| `qualification_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `qualification key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `field_of_study` | `VARCHAR(150)` | YES — Optional field; omitted when not applicable. | — | Stores field of study for `candidate education`. | `Internal` |
| `start_month` | `DATE` | YES — Optional field; omitted when not applicable. | — | Stores start month for `candidate education`. | `Internal` |
| `end_month` | `DATE` | YES — Optional field; omitted when not applicable. | — | Stores end month for `candidate education`. | `Internal` |
| `grade_value` | `VARCHAR(40)` | YES — Optional field; omitted when not applicable. | — | Stores grade value for `candidate education`. | `Internal` |
| `grade_scale` | `VARCHAR(40)` | YES — Optional field; omitted when not applicable. | — | Stores grade scale for `candidate education`. | `Internal` |
| `country_code` | `CHAR(2)` | YES — Optional relationship to `master.country(country_code)`. | FK -> `master.country(country_code)` | ISO 3166-1 alpha-2 two-letter country code. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_experience` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (2):** `((end_month IS NULL) OR (start_month IS NULL) OR (end_month >= start_month))`; `((NOT is_current) OR (end_month IS NULL))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.candidate_experience`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `organisation_name` | `VARCHAR(200)` | NO — Mandatory business field. | — | Stores organisation name for `candidate experience`. | `Internal` |
| `job_title` | `VARCHAR(150)` | NO — Mandatory business field. | — | Stores job title for `candidate experience`. | `Internal` |
| `employment_type_key` | `TEXT` | YES — Optional relationship to `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `employment type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `start_month` | `DATE` | YES — Optional field; omitted when not applicable. | — | Stores start month for `candidate experience`. | `Internal` |
| `end_month` | `DATE` | YES — Optional field; omitted when not applicable. | — | Stores end month for `candidate experience`. | `Internal` |
| `is_current` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Boolean flag controlling or indicating whether is current. | `Internal` |
| `description` | `TEXT` | YES — Optional descriptive or supplemental detail. | — | Stores description for `candidate experience`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_language` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.candidate_language`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)`, UNIQUE | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `language_code` | `VARCHAR(15)` | NO — Required controlled lookup/status code. | UNIQUE | Stores language code for `candidate language`. | `Internal` |
| `proficiency_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `proficiency key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_profile` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `(total_experience_months >= 0)`; `((profile_completion_score >= (0)::numeric) AND (profile_completion_score <= (100)::numeric))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.candidate_profile`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `full_name` | `VARCHAR(150)` | NO — Mandatory business field. | — | Stores full name for `candidate profile`. | `Personal` |
| `headline` | `VARCHAR(200)` | YES — Optional field; omitted when not applicable. | — | Stores headline for `candidate profile`. | `Personal` |
| `summary` | `TEXT` | YES — Optional descriptive or supplemental detail. | — | Stores summary for `candidate profile`. | `Personal` |
| `date_of_birth` | `DATE` | YES — Optional field; omitted when not applicable. | — | Stores date of birth for `candidate profile`. | `Personal` |
| `current_country_code` | `CHAR(2)` | YES — Optional relationship to `master.country(country_code)`. | FK -> `master.country(country_code)` | Foreign key linking `current country code` to `master.country(country_code)`. | `Internal` |
| `current_city_name` | `VARCHAR(120)` | YES — Optional field; omitted when not applicable. | — | Stores current city name for `candidate profile`. | `Personal` |
| `total_experience_months` | `INTEGER` | NO — Required value (defaults to `0`). | DEFAULT `0` | Stores total experience months for `candidate profile`. | `Internal` |
| `profile_visibility_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'profile_visibility.private'::text` | Foreign key linking `profile visibility key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile_completion_score` | `NUMERIC({'precision': 5, 'scale': 2})` | NO — Required value (defaults to `0`). | DEFAULT `0` | Stores profile completion score for `candidate profile`. | `Internal` |
| `preferred_language` | `VARCHAR(15)` | NO — Required value (defaults to `'en'::character varying`). | DEFAULT `'en'::character varying` | Stores preferred language for `candidate profile`. | `Internal` |
| `profile_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'profile_status.active'::text` | Foreign key linking `profile status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |
| `updated_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that last modified this record (`NULL` if system-generated). | `Personal` |
| `deleted_at` | `TIMESTAMPTZ` | YES — Soft-delete timestamp; `NULL` while the record is active. | — | UTC soft-delete timestamp; non-null indicates logical deletion. | `Internal` |

### `profile.candidate_project` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((end_date IS NULL) OR (start_date IS NULL) OR (end_date >= start_date))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.candidate_project`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `project_name` | `VARCHAR(180)` | NO — Mandatory business field. | — | Stores project name for `candidate project`. | `Internal` |
| `role_name` | `VARCHAR(150)` | YES — Optional field; omitted when not applicable. | — | Stores role name for `candidate project`. | `Internal` |
| `description` | `TEXT` | YES — Optional descriptive or supplemental detail. | — | Stores description for `candidate project`. | `Internal` |
| `start_date` | `DATE` | YES — Optional field; omitted when not applicable. | — | Stores start date for `candidate project`. | `Internal` |
| `end_date` | `DATE` | YES — Optional field; omitted when not applicable. | — | Stores end date for `candidate project`. | `Internal` |
| `project_url` | `VARCHAR(500)` | YES — Optional field; omitted when not applicable. | — | Stores project url for `candidate project`. | `Internal` |
| `outcome` | `VARCHAR(500)` | YES — Optional field; omitted when not applicable. | — | Stores outcome for `candidate project`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_skill` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((years_experience IS NULL) OR (years_experience >= (0)::numeric))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `candidate_profile_id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `skill_id` | `UUID` | NO — Required foreign key referencing `master.skill(id)`. | FK -> `master.skill(id)` | Foreign key linking `skill id` to `master.skill(id)`. | `Internal` |
| `proficiency_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'proficiency.working'::text` | Foreign key linking `proficiency key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `years_experience` | `NUMERIC({'precision': 4, 'scale': 1})` | YES — Optional field; omitted when not applicable. | — | Stores years experience for `candidate skill`. | `Internal` |
| `is_primary` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Boolean flag controlling or indicating whether is primary. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_tenant_affiliation` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((end_date IS NULL) OR (start_date IS NULL) OR (end_date >= start_date))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.candidate_tenant_affiliation`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant(id)`. | FK -> `tenant.tenant(id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)`, UNIQUE | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `affiliation_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, UNIQUE | Foreign key linking `affiliation type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `external_student_or_member_ref` | `VARCHAR(120)` | YES — Populated only when linked to an external IdP or third-party integration. | — | Stores external student or member ref for `candidate tenant affiliation`. | `Internal` |
| `start_date` | `DATE` | YES — Optional field; omitted when not applicable. | — | Stores start date for `candidate tenant affiliation`. | `Internal` |
| `end_date` | `DATE` | YES — Optional field; omitted when not applicable. | — | Stores end date for `candidate tenant affiliation`. | `Internal` |
| `affiliation_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'affiliation_status.active'::text` | Foreign key linking `affiliation status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.job_search_event` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(result_count >= 0)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `profile.job_search_event`. | `Internal` |
| `candidate_profile_id` | `UUID` | YES — Optional relationship to `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `query_text` | `VARCHAR(500)` | YES — Optional field; omitted when not applicable. | — | Stores query text for `job search event`. | `Internal` |
| `filters` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Stores filters for `job search event`. | `Internal` |
| `result_count` | `INTEGER` | NO — Required value (defaults to `0`). | DEFAULT `0` | Aggregate counter tracking the number of result. | `Internal` |
| `searched_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when searched occurred. | `Internal` |
| `session_id` | `UUID` | YES — Optional field; omitted when not applicable. | — | Stores session id for `job search event`. | `Internal` |

### `profile.resume_document` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (2):** `(version_number > 0)`; `(file_size_bytes > 0)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.resume_document`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)`, UNIQUE | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `version_number` | `INTEGER` | NO — Mandatory business field. | UNIQUE | Stores version number for `resume document`. | `Internal` |
| `object_storage_key` | `VARCHAR(500)` | NO — Required controlled lookup/status code. | — | Controlled vocabulary key from `master.lookup_value` representing object storage. | `Internal` |
| `file_name` | `VARCHAR(255)` | NO — Mandatory business field. | — | Stores file name for `resume document`. | `Internal` |
| `mime_type` | `VARCHAR(120)` | NO — Mandatory business field. | — | Stores mime type for `resume document`. | `Internal` |
| `file_size_bytes` | `BIGINT` | NO — Mandatory business field. | — | Stores file size bytes for `resume document`. | `Internal` |
| `sha256_checksum` | `CHAR(64)` | NO — Mandatory business field. | — | Stores sha256 checksum for `resume document`. | `Internal` |
| `document_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'document_status.quarantined'::text` | Foreign key linking `document status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `language_code` | `VARCHAR(15)` | YES — Optional field; omitted when not applicable. | — | Stores language code for `resume document`. | `Internal` |
| `is_current` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Boolean flag controlling or indicating whether is current. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.resume_template` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.resume_template`. | `Internal` |
| `template_code` | `VARCHAR(80)` | NO — Required controlled lookup/status code. | UNIQUE | Stores template code for `resume template`. | `Internal` |
| `template_name` | `VARCHAR(160)` | NO — Mandatory business field. | — | Stores template name for `resume template`. | `Internal` |
| `description` | `VARCHAR(500)` | YES — Optional descriptive or supplemental detail. | — | Stores description for `resume template`. | `Internal` |
| `is_active` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag indicating whether this record is currently active for selection. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |

### `profile.resume_template_translation` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `resume_template_id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, FK -> `profile.resume_template(id)` | Primary key identifying a row in `profile.resume_template_translation`. | `Personal` |
| `language_code` | `VARCHAR(15)` | NO — Required controlled lookup/status code. | — | Stores language code for `resume template translation`. | `Internal` |
| `display_name` | `VARCHAR(160)` | NO — Mandatory business field. | — | Stores display name for `resume template translation`. | `Personal` |
| `help_text` | `VARCHAR(1000)` | YES — Optional field; omitted when not applicable. | — | Stores help text for `resume template translation`. | `Internal` |

### `profile.self_assessment` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (4):** `((completed_at IS NULL) OR (completed_at >= started_at))`; `((score IS NULL) OR (score >= (0)::numeric))`; `((maximum_score IS NULL) OR (maximum_score > (0)::numeric))`; `((score IS NULL) OR (maximum_score IS NULL) OR (score <= maximum_score))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.self_assessment`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `assessment_code` | `VARCHAR(80)` | NO — Required controlled lookup/status code. | — | Stores assessment code for `self assessment`. | `Internal` |
| `title` | `VARCHAR(180)` | NO — Mandatory business field. | — | Stores title for `self assessment`. | `Internal` |
| `started_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when started occurred. | `Internal` |
| `completed_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when completed occurred. | `Internal` |
| `score` | `NUMERIC({'precision': 7, 'scale': 2})` | YES — Optional field; omitted when not applicable. | — | Stores score for `self assessment`. | `Internal` |
| `maximum_score` | `NUMERIC({'precision': 7, 'scale': 2})` | YES — Optional field; omitted when not applicable. | — | Stores maximum score for `self assessment`. | `Internal` |
| `result_payload` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Stores result payload for `self assessment`. | `Internal` |

### `profile.self_assessment_response` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `profile.self_assessment_response`. | `Internal` |
| `self_assessment_id` | `UUID` | NO — Required foreign key referencing `profile.self_assessment(id)`. | FK -> `profile.self_assessment(id)`, UNIQUE | Foreign key linking `self assessment id` to `profile.self_assessment(id)`. | `Internal` |
| `question_key` | `VARCHAR(100)` | NO — Required controlled lookup/status code. | UNIQUE | Controlled vocabulary key from `master.lookup_value` representing question. | `Internal` |
| `response_payload` | `JSONB` | NO — Mandatory business field. | — | Stores response payload for `self assessment response`. | `Internal` |
| `score` | `NUMERIC({'precision': 7, 'scale': 2})` | YES — Optional field; omitted when not applicable. | — | Stores score for `self assessment response`. | `Internal` |
| `answered_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when answered occurred. | `Internal` |

### `profile.v_candidate_discovery` (VIEW)

- **Security:** VIEW (inherits underlying RLS)

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | YES — Optional field; omitted when not applicable. | — | Stores id for `v candidate discovery`. | `Internal` |
| `full_name` | `VARCHAR(150)` | YES — Optional field; omitted when not applicable. | — | Stores full name for `v candidate discovery`. | `Personal` |
| `headline` | `VARCHAR(200)` | YES — Optional field; omitted when not applicable. | — | Stores headline for `v candidate discovery`. | `Personal` |
| `summary` | `TEXT` | YES — Optional descriptive or supplemental detail. | — | Stores summary for `v candidate discovery`. | `Personal` |
| `current_country_code` | `CHAR(2)` | YES — Optional field; omitted when not applicable. | — | Stores current country code for `v candidate discovery`. | `Internal` |
| `current_city_name` | `VARCHAR(120)` | YES — Optional field; omitted when not applicable. | — | Stores current city name for `v candidate discovery`. | `Personal` |
| `total_experience_months` | `INTEGER` | YES — Optional field; omitted when not applicable. | — | Stores total experience months for `v candidate discovery`. | `Internal` |
| `profile_visibility_key` | `TEXT` | YES — Optional field; omitted when not applicable. | — | Controlled vocabulary key from `master.lookup_value` representing profile visibility. | `Internal` |
| `profile_completion_score` | `NUMERIC({'precision': 5, 'scale': 2})` | YES — Optional field; omitted when not applicable. | — | Stores profile completion score for `v candidate discovery`. | `Internal` |
| `preferred_language` | `VARCHAR(15)` | YES — Optional field; omitted when not applicable. | — | Stores preferred language for `v candidate discovery`. | `Internal` |
| `updated_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp when the record was last modified. | `Internal` |

---

## Schema `recruitment`

Tenant-owned job requisitions, screening questionnaires, canonical applications, recruiter team assignments, and university visibility grants.

### `recruitment.application` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `(attempt_number > 0)`; `(row_version > 0)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `recruitment.application`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `recruitment.job_requirement(tenant_id)`. | FK -> `recruitment.job_requirement(tenant_id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `job_requirement_id` | `UUID` | NO — Required foreign key referencing `recruitment.job_requirement(tenant_id)`. | FK -> `recruitment.job_requirement(tenant_id)`, UNIQUE | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)`, UNIQUE | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `attempt_number` | `SMALLINT` | NO — Required value (defaults to `1`). | UNIQUE, DEFAULT `1` | Stores attempt number for `application`. | `Internal` |
| `application_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'application_status.applied'::text` | Foreign key linking `application status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `application_source_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'application_source.direct'::text` | Foreign key linking `application source key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `cover_note` | `TEXT` | YES — Optional field; omitted when not applicable. | — | Stores cover note for `application`. | `Internal` |
| `submitted_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when submitted occurred. | `Internal` |
| `withdrawn_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when withdrawn occurred. | `Internal` |
| `row_version` | `INTEGER` | NO — Required value (defaults to `1`). | DEFAULT `1` | Optimistic concurrency control counter incremented on updates to prevent lost writes. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |
| `updated_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that last modified this record (`NULL` if system-generated). | `Personal` |

### `recruitment.application_answer` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `recruitment.application_answer`. | `Internal` |
| `application_id` | `UUID` | NO — Required foreign key referencing `recruitment.application(id)`. | FK -> `recruitment.application(id)`, UNIQUE | Reference to the canonical job application in `recruitment.application`. | `Internal` |
| `question_id` | `UUID` | NO — Required foreign key referencing `recruitment.questionnaire_question(id)`. | FK -> `recruitment.questionnaire_question(id)`, UNIQUE | Foreign key linking `question id` to `recruitment.questionnaire_question(id)`. | `Internal` |
| `answer_text` | `TEXT` | YES — Optional field; omitted when not applicable. | — | Stores answer text for `application answer`. | `Internal` |
| `answered_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when answered occurred. | `Internal` |

### `recruitment.application_answer_option` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `application_answer_id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, FK -> `recruitment.application_answer(question_id)` | Primary key identifying a row in `recruitment.application_answer_option`. | `Internal` |
| `question_option_id` | `UUID` | NO — Required foreign key referencing `recruitment.question_option(question_id)`. | FK -> `recruitment.question_option(question_id)` | Foreign key linking `question option id` to `recruitment.question_option(question_id)`. | `Internal` |
| `question_id` | `UUID` | NO — Required foreign key referencing `recruitment.question_option(question_id)`. | FK -> `recruitment.question_option(question_id)` | Foreign key linking `question id` to `recruitment.question_option(question_id)`. | `Internal` |

### `recruitment.application_status_event` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `recruitment.application_status_event`. | `Internal` |
| `application_id` | `UUID` | NO — Required foreign key referencing `recruitment.application(id)`. | FK -> `recruitment.application(id)` | Reference to the canonical job application in `recruitment.application`. | `Internal` |
| `previous_status_key` | `TEXT` | YES — Optional relationship to `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `previous status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `new_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `new status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `changed_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when changed occurred. | `Internal` |
| `changed_by` | `UUID` | YES — Optional relationship to `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `changed by` to `identity.user_account(id)`. | `Internal` |
| `note` | `VARCHAR(1000)` | YES — Optional field; omitted when not applicable. | — | Stores note for `application status event`. | `Internal` |
| `metadata` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `recruitment.application_visibility_grant` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `((expires_at IS NULL) OR (expires_at > granted_at))`; `((revoked_at IS NULL) OR (revoked_at >= granted_at))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `recruitment.application_visibility_grant`. | `Internal` |
| `application_id` | `UUID` | NO — Required foreign key referencing `recruitment.application(id)`. | FK -> `recruitment.application(id)`, UNIQUE | Reference to the canonical job application in `recruitment.application`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant(id)`. | FK -> `tenant.tenant(id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `purpose_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, UNIQUE | Foreign key linking `purpose key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `granted_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when granted occurred. | `Internal` |
| `expires_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when expires occurred. | `Internal` |
| `revoked_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when revoked occurred. | `Internal` |
| `granted_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | Foreign key linking `granted by` to `identity.user_account(id)`. | `Personal` |

### `recruitment.candidate_referral` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((referral_status)::text = ANY ((ARRAY['submitted'::character varying, 'reviewing'::character varying, 'accepted'::character varying, 'rejected'::character varying, 'expired'::character varying])::text[]))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `recruitment.candidate_referral`. | `Internal` |
| `referrer_user_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `referrer user id` to `identity.user_account(id)`. | `Internal` |
| `referred_candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)` | Foreign key linking `referred candidate profile id` to `profile.candidate_profile(id)`. | `Personal` |
| `job_requirement_id` | `UUID` | YES — Optional relationship to `recruitment.job_requirement(id)`. | FK -> `recruitment.job_requirement(id)` | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `referral_code` | `VARCHAR(80)` | NO — Required controlled lookup/status code. | UNIQUE | Stores referral code for `candidate referral`. | `Internal` |
| `referral_status` | `VARCHAR(40)` | NO — Required value (defaults to `'submitted'::character varying`). | DEFAULT `'submitted'::character varying` | Stores referral status for `candidate referral`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `accepted_at` | `TIMESTAMPTZ` | YES — Event timestamp; `NULL` until the milestone occurs. | — | UTC timestamp recording when accepted occurred. | `Internal` |

### `recruitment.job_questionnaire` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `recruitment.job_questionnaire`. | `Internal` |
| `job_requirement_id` | `UUID` | NO — Required foreign key referencing `recruitment.job_requirement(id)`. | FK -> `recruitment.job_requirement(id)`, UNIQUE | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `title` | `VARCHAR(180)` | NO — Mandatory business field. | — | Stores title for `job questionnaire`. | `Internal` |
| `is_required` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Boolean flag controlling or indicating whether is required. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |

### `recruitment.job_requirement` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (10):** `(positions_available > 0)`; `((minimum_experience_months IS NULL) OR (minimum_experience_months >= 0))`; `((maximum_experience_months IS NULL) OR (maximum_experience_months >= 0))`; `(row_version > 0)` ...

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `recruitment.job_requirement`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant(id)`. | FK -> `tenant.tenant(id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `organisation_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(tenant_id)`. | FK -> `organisation.organisation(tenant_id)` | Reference to the employer, university, or agency organisation. | `Internal` |
| `public_id` | `VARCHAR(40)` | NO — Mandatory business field. | UNIQUE | Stores public id for `job requirement`. | `Internal` |
| `title` | `VARCHAR(200)` | NO — Mandatory business field. | — | Stores title for `job requirement`. | `Public` |
| `description` | `TEXT` | NO — Mandatory business field. | — | Stores description for `job requirement`. | `Public` |
| `job_category_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `job category key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `employment_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `employment type key` to `master.lookup_value(lookup_key)`. | `Public` |
| `work_arrangement_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `work arrangement key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `job_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'job_status.draft'::text` | Foreign key linking `job status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `seniority_key` | `TEXT` | YES — Optional relationship to `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `seniority key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `country_code` | `CHAR(2)` | YES — Optional relationship to `master.country(country_code)`. | FK -> `master.country(country_code)` | ISO 3166-1 alpha-2 two-letter country code. | `Internal` |
| `city_name` | `VARCHAR(120)` | YES — Optional field; omitted when not applicable. | — | Stores city name for `job requirement`. | `Personal` |
| `positions_available` | `INTEGER` | NO — Required value (defaults to `1`). | DEFAULT `1` | Stores positions available for `job requirement`. | `Internal` |
| `minimum_experience_months` | `INTEGER` | YES — Optional field; omitted when not applicable. | — | Stores minimum experience months for `job requirement`. | `Internal` |
| `maximum_experience_months` | `INTEGER` | YES — Optional field; omitted when not applicable. | — | Stores maximum experience months for `job requirement`. | `Internal` |
| `salary_min` | `NUMERIC({'precision': 14, 'scale': 2})` | YES — Compensation details may be undisclosed or negotiated. | — | Minimum offered compensation amount for the role. | `Sensitive` |
| `salary_max` | `NUMERIC({'precision': 14, 'scale': 2})` | YES — Compensation details may be undisclosed or negotiated. | — | Maximum offered compensation amount for the role. | `Sensitive` |
| `salary_currency_code` | `CHAR(3)` | YES — Compensation details may be undisclosed or negotiated. | FK -> `master.currency(currency_code)` | Foreign key linking `salary currency code` to `master.currency(currency_code)`. | `Sensitive` |
| `salary_period_key` | `TEXT` | YES — Compensation details may be undisclosed or negotiated. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `salary period key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `open_to_consultants` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Stores open to consultants for `job requirement`. | `Internal` |
| `published_at` | `TIMESTAMPTZ` | YES — Event timestamp; `NULL` until the milestone occurs. | — | UTC timestamp recording when published occurred. | `Public` |
| `application_deadline` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | Stores application deadline for `job requirement`. | `Internal` |
| `source_system` | `VARCHAR(80)` | YES — Optional field; omitted when not applicable. | UNIQUE | Stores source system for `job requirement`. | `Internal` |
| `source_record_id` | `VARCHAR(160)` | YES — Optional field; omitted when not applicable. | UNIQUE | Stores source record id for `job requirement`. | `Internal` |
| `row_version` | `INTEGER` | NO — Required value (defaults to `1`). | DEFAULT `1` | Optimistic concurrency control counter incremented on updates to prevent lost writes. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |
| `updated_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that last modified this record (`NULL` if system-generated). | `Personal` |
| `deleted_at` | `TIMESTAMPTZ` | YES — Soft-delete timestamp; `NULL` while the record is active. | — | UTC soft-delete timestamp; non-null indicates logical deletion. | `Internal` |

### `recruitment.job_skill` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((minimum_years IS NULL) OR (minimum_years >= (0)::numeric))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `job_requirement_id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, FK -> `recruitment.job_requirement(id)` | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `skill_id` | `UUID` | NO — Required foreign key referencing `master.skill(id)`. | FK -> `master.skill(id)` | Foreign key linking `skill id` to `master.skill(id)`. | `Internal` |
| `is_required` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag controlling or indicating whether is required. | `Internal` |
| `minimum_years` | `NUMERIC({'precision': 4, 'scale': 1})` | YES — Optional field; omitted when not applicable. | — | Stores minimum years for `job skill`. | `Internal` |

### `recruitment.job_team_member` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((revoked_at IS NULL) OR (revoked_at >= assigned_at))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `recruitment.job_team_member`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `job_requirement_id` | `UUID` | NO — Required foreign key referencing `recruitment.job_requirement(tenant_id)`. | FK -> `recruitment.job_requirement(tenant_id)`, UNIQUE | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `member_role_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `member role key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `assigned_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when assigned occurred. | `Internal` |
| `assigned_by` | `UUID` | YES — Optional relationship to `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `assigned by` to `identity.user_account(id)`. | `Internal` |
| `revoked_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when revoked occurred. | `Internal` |
| `revoked_by` | `UUID` | YES — Optional relationship to `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `revoked by` to `identity.user_account(id)`. | `Internal` |

### `recruitment.profile_access_event` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `recruitment.profile_access_event`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `actor_user_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `actor user id` to `identity.user_account(id)`. | `Personal` |
| `tenant_id` | `UUID` | YES — `NULL` for platform-wide/global records not owned by a single tenant. | FK -> `tenant.tenant(id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `access_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `access type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `purpose_key` | `TEXT` | YES — Optional relationship to `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `purpose key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `credit_ledger_entry_id` | `UUID` | YES — Optional relationship to `billing.wallet_ledger_entry(id)`. | FK -> `billing.wallet_ledger_entry(id)` | Foreign key linking `credit ledger entry id` to `billing.wallet_ledger_entry(id)`. | `Internal` |
| `occurred_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `metadata` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `recruitment.question_option` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `recruitment.question_option`. | `Internal` |
| `question_id` | `UUID` | NO — Required foreign key referencing `recruitment.questionnaire_question(id)`. | FK -> `recruitment.questionnaire_question(id)`, UNIQUE | Foreign key linking `question id` to `recruitment.questionnaire_question(id)`. | `Internal` |
| `option_text` | `VARCHAR(500)` | NO — Mandatory business field. | — | Stores option text for `question option`. | `Internal` |
| `display_order` | `INTEGER` | NO — Required value (defaults to `0`). | UNIQUE, DEFAULT `0` | Stores display order for `question option`. | `Internal` |

### `recruitment.questionnaire_question` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `recruitment.questionnaire_question`. | `Internal` |
| `questionnaire_id` | `UUID` | NO — Required foreign key referencing `recruitment.job_questionnaire(id)`. | FK -> `recruitment.job_questionnaire(id)`, UNIQUE | Foreign key linking `questionnaire id` to `recruitment.job_questionnaire(id)`. | `Internal` |
| `question_text` | `TEXT` | NO — Mandatory business field. | — | Stores question text for `questionnaire question`. | `Internal` |
| `question_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `question type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `display_order` | `INTEGER` | NO — Required value (defaults to `0`). | UNIQUE, DEFAULT `0` | Stores display order for `questionnaire question`. | `Internal` |
| `is_required` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Boolean flag controlling or indicating whether is required. | `Internal` |

### `recruitment.saved_job` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `candidate_profile_id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `job_requirement_id` | `UUID` | NO — Required foreign key referencing `recruitment.job_requirement(id)`. | FK -> `recruitment.job_requirement(id)` | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `saved_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when saved occurred. | `Internal` |

---

## Schema `sourcing`

External/agency consultant sourcing engagements and candidate submissions.

### `sourcing.consultant_engagement` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((accepted_at IS NULL) OR (responded_at IS NOT NULL))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `sourcing.consultant_engagement`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `sourcing_request_id` | `UUID` | NO — Required foreign key referencing `sourcing.sourcing_request(id)`. | FK -> `sourcing.sourcing_request(id)`, UNIQUE | Foreign key linking `sourcing request id` to `sourcing.sourcing_request(id)`. | `Internal` |
| `consultant_user_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)`, UNIQUE | Foreign key linking `consultant user id` to `tenant.tenant_membership(user_account_id)`. | `Internal` |
| `engagement_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'engagement_status.invited'::text` | Foreign key linking `engagement status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `invited_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when invited occurred. | `Internal` |
| `responded_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when responded occurred. | `Internal` |
| `accepted_at` | `TIMESTAMPTZ` | YES — Event timestamp; `NULL` until the milestone occurs. | — | UTC timestamp recording when accepted occurred. | `Internal` |
| `revoked_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when revoked occurred. | `Internal` |

### `sourcing.outreach_event` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `sourcing.outreach_event`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant(id)`. | FK -> `tenant.tenant(id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `actor_user_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `actor user id` to `identity.user_account(id)`. | `Personal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)` | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `channel_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `channel key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `outcome_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `outcome key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `occurred_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `provider_reference` | `VARCHAR(180)` | YES — Optional field; omitted when not applicable. | — | Stores provider reference for `outreach event`. | `Internal` |
| `metadata` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `sourcing.sourced_candidate` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `sourcing.sourced_candidate`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `sourcing.consultant_engagement(tenant_id)`. | FK -> `sourcing.consultant_engagement(tenant_id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `consultant_engagement_id` | `UUID` | NO — Required foreign key referencing `sourcing.consultant_engagement(tenant_id)`. | FK -> `sourcing.consultant_engagement(tenant_id)`, UNIQUE | Foreign key linking `consultant engagement id` to `sourcing.consultant_engagement(tenant_id)`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)`, UNIQUE | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `sourced_candidate_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'sourced_candidate_status.submitted'::text` | Foreign key linking `sourced candidate status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `submitted_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when submitted occurred. | `Internal` |
| `reviewed_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when reviewed occurred. | `Internal` |
| `reviewed_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | Foreign key linking `reviewed by` to `identity.user_account(id)`. | `Personal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

### `sourcing.sourcing_request` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(target_count > 0)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `sourcing.sourcing_request`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `job_requirement_id` | `UUID` | NO — Required foreign key referencing `recruitment.job_requirement(tenant_id)`. | FK -> `recruitment.job_requirement(tenant_id)` | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `requester_user_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)` | Foreign key linking `requester user id` to `tenant.tenant_membership(user_account_id)`. | `Internal` |
| `request_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'sourcing_request_status.open'::text` | Foreign key linking `request status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `brief` | `TEXT` | YES — Optional field; omitted when not applicable. | — | Stores brief for `sourcing request`. | `Internal` |
| `target_count` | `INTEGER` | NO — Required value (defaults to `1`). | DEFAULT `1` | Aggregate counter tracking the number of target. | `Internal` |
| `due_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when due occurred. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |

---

## Schema `gig`

Separate gig marketplace: worker profiles, availability slots, service offerings, requests, applications, and conflict-free assignments.

### `gig.external_fulfilment_reference` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `gig.external_fulfilment_reference`. | `Internal` |
| `gig_assignment_id` | `UUID` | NO — Required foreign key referencing `gig.gig_assignment(id)`. | FK -> `gig.gig_assignment(id)`, UNIQUE | Foreign key linking `gig assignment id` to `gig.gig_assignment(id)`. | `Internal` |
| `provider_code` | `VARCHAR(80)` | NO — Required controlled lookup/status code. | UNIQUE | Stores provider code for `external fulfilment reference`. | `Internal` |
| `external_reference` | `VARCHAR(180)` | NO — Mandatory business field. | UNIQUE | Stores external reference for `external fulfilment reference`. | `Internal` |
| `external_status` | `VARCHAR(80)` | YES — Populated only when linked to an external IdP or third-party integration. | — | Stores external status for `external fulfilment reference`. | `Internal` |
| `estimated_earnings` | `NUMERIC({'precision': 14, 'scale': 2})` | YES — Optional field; omitted when not applicable. | — | Stores estimated earnings for `external fulfilment reference`. | `Internal` |
| `total_earnings` | `NUMERIC({'precision': 14, 'scale': 2})` | YES — Optional field; omitted when not applicable. | — | Stores total earnings for `external fulfilment reference`. | `Internal` |
| `projected_earnings` | `NUMERIC({'precision': 14, 'scale': 2})` | YES — Optional field; omitted when not applicable. | — | Stores projected earnings for `external fulfilment reference`. | `Internal` |
| `currency_code` | `CHAR(3)` | YES — Optional relationship to `master.currency(currency_code)`. | FK -> `master.currency(currency_code)` | ISO 4217 three-letter currency code. | `Internal` |
| `last_reconciled_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when last reconciled occurred. | `Internal` |
| `raw_payload_hash` | `CHAR(64)` | YES — Optional field; omitted when not applicable. | — | Stores raw payload hash for `external fulfilment reference`. | `Sensitive` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |

### `gig.gig_application` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `gig.gig_application`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `gig.gig_request(tenant_id)`. | FK -> `gig.gig_request(tenant_id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `gig_request_id` | `UUID` | NO — Required foreign key referencing `gig.gig_request(tenant_id)`. | FK -> `gig.gig_request(tenant_id)`, UNIQUE | Foreign key linking `gig request id` to `gig.gig_request(tenant_id)`. | `Internal` |
| `gig_worker_profile_id` | `UUID` | NO — Required foreign key referencing `gig.gig_worker_profile(id)`. | FK -> `gig.gig_worker_profile(id)`, UNIQUE | Foreign key linking `gig worker profile id` to `gig.gig_worker_profile(id)`. | `Personal` |
| `application_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'gig_application_status.applied'::text` | Foreign key linking `application status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `cover_note` | `TEXT` | YES — Optional field; omitted when not applicable. | — | Stores cover note for `gig application`. | `Internal` |
| `applied_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when applied occurred. | `Internal` |
| `reviewed_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when reviewed occurred. | `Internal` |
| `reviewed_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | Foreign key linking `reviewed by` to `identity.user_account(id)`. | `Personal` |

### `gig.gig_assignment` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(end_at > start_at)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `gig.gig_assignment`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `gig.gig_request(tenant_id)`. | FK -> `gig.gig_request(tenant_id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `gig_application_id` | `UUID` | NO — Required foreign key referencing `gig.gig_application(tenant_id)`. | FK -> `gig.gig_application(tenant_id)`, UNIQUE | Foreign key linking `gig application id` to `gig.gig_application(tenant_id)`. | `Internal` |
| `gig_worker_profile_id` | `UUID` | NO — Required foreign key referencing `gig.gig_worker_profile(id)`. | FK -> `gig.gig_worker_profile(id)` | Foreign key linking `gig worker profile id` to `gig.gig_worker_profile(id)`. | `Personal` |
| `gig_request_id` | `UUID` | NO — Required foreign key referencing `gig.gig_request(tenant_id)`. | FK -> `gig.gig_request(tenant_id)` | Foreign key linking `gig request id` to `gig.gig_request(tenant_id)`. | `Internal` |
| `start_at` | `TIMESTAMPTZ` | NO — Mandatory business field. | — | UTC timestamp recording when start occurred. | `Internal` |
| `end_at` | `TIMESTAMPTZ` | NO — Mandatory business field. | — | UTC timestamp recording when end occurred. | `Internal` |
| `assignment_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'gig_assignment_status.assigned'::text` | Foreign key linking `assignment status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |

### `gig.gig_rating` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((rating >= 1) AND (rating <= 5))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `gig.gig_rating`. | `Internal` |
| `gig_assignment_id` | `UUID` | NO — Required foreign key referencing `gig.gig_assignment(id)`. | FK -> `gig.gig_assignment(id)`, UNIQUE | Foreign key linking `gig assignment id` to `gig.gig_assignment(id)`. | `Internal` |
| `rater_user_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)`, UNIQUE | Foreign key linking `rater user id` to `identity.user_account(id)`. | `Internal` |
| `rating` | `SMALLINT` | NO — Mandatory business field. | — | Stores rating for `gig rating`. | `Internal` |
| `review_text` | `VARCHAR(1500)` | YES — Optional field; omitted when not applicable. | — | Stores review text for `gig rating`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |

### `gig.gig_request` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (5):** `(capacity > 0)`; `(accepted_count >= 0)`; `(price_amount >= (0)::numeric)`; `(end_at > start_at)` ...

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `gig.gig_request`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(tenant_id)`. | FK -> `organisation.organisation(tenant_id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `requester_organisation_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(tenant_id)`. | FK -> `organisation.organisation(tenant_id)` | Foreign key linking `requester organisation id` to `organisation.organisation(tenant_id)`. | `Internal` |
| `public_id` | `VARCHAR(40)` | NO — Mandatory business field. | UNIQUE | Stores public id for `gig request`. | `Internal` |
| `title` | `VARCHAR(200)` | NO — Mandatory business field. | — | Stores title for `gig request`. | `Internal` |
| `description` | `TEXT` | NO — Mandatory business field. | — | Stores description for `gig request`. | `Internal` |
| `service_category_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `service category key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `request_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'gig_request_status.open'::text` | Foreign key linking `request status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `start_at` | `TIMESTAMPTZ` | NO — Mandatory business field. | — | UTC timestamp recording when start occurred. | `Internal` |
| `end_at` | `TIMESTAMPTZ` | NO — Mandatory business field. | — | UTC timestamp recording when end occurred. | `Internal` |
| `capacity` | `INTEGER` | NO — Required value (defaults to `1`). | DEFAULT `1` | Maximum number of concurrent workers allowed for this gig request. | `Personal` |
| `accepted_count` | `INTEGER` | NO — Required value (defaults to `0`). | DEFAULT `0` | Current count of accepted gig workers, kept consistent with `capacity` in the same transaction. | `Internal` |
| `pricing_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `pricing type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `price_amount` | `NUMERIC({'precision': 14, 'scale': 2})` | NO — Mandatory business field. | — | Stores price amount for `gig request`. | `Sensitive` |
| `currency_code` | `CHAR(3)` | NO — Required foreign key referencing `master.currency(currency_code)`. | FK -> `master.currency(currency_code)` | ISO 4217 three-letter currency code. | `Internal` |
| `external_fulfilment_required` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Stores external fulfilment required for `gig request`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |

### `gig.gig_service_offering` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(rate_amount >= (0)::numeric)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `gig.gig_service_offering`. | `Internal` |
| `gig_worker_profile_id` | `UUID` | NO — Required foreign key referencing `gig.gig_worker_profile(id)`. | FK -> `gig.gig_worker_profile(id)` | Foreign key linking `gig worker profile id` to `gig.gig_worker_profile(id)`. | `Personal` |
| `category_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `category key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `title` | `VARCHAR(180)` | NO — Mandatory business field. | — | Stores title for `gig service offering`. | `Internal` |
| `description` | `TEXT` | YES — Optional descriptive or supplemental detail. | — | Stores description for `gig service offering`. | `Internal` |
| `rate_amount` | `NUMERIC({'precision': 14, 'scale': 2})` | NO — Mandatory business field. | — | Stores rate amount for `gig service offering`. | `Internal` |
| `currency_code` | `CHAR(3)` | NO — Required foreign key referencing `master.currency(currency_code)`. | FK -> `master.currency(currency_code)` | ISO 4217 three-letter currency code. | `Internal` |
| `rate_unit_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `rate unit key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `is_active` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag indicating whether this record is currently active for selection. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |

### `gig.gig_worker_profile` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `gig.gig_worker_profile`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `public_name` | `VARCHAR(150)` | NO — Mandatory business field. | — | Stores public name for `gig worker profile`. | `Internal` |
| `bio` | `TEXT` | YES — Optional descriptive or supplemental detail. | — | Stores bio for `gig worker profile`. | `Personal` |
| `home_country_code` | `CHAR(2)` | YES — Optional relationship to `master.country(country_code)`. | FK -> `master.country(country_code)` | Foreign key linking `home country code` to `master.country(country_code)`. | `Internal` |
| `worker_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'gig_worker_status.active'::text` | Foreign key linking `worker status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |

### `gig.worker_availability` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `(NOT isempty(available_window))`; `(lower_inc(available_window) AND (NOT upper_inc(available_window)))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `gig.worker_availability`. | `Internal` |
| `gig_worker_profile_id` | `UUID` | NO — Required foreign key referencing `gig.gig_worker_profile(id)`. | FK -> `gig.gig_worker_profile(id)` | Foreign key linking `gig worker profile id` to `gig.gig_worker_profile(id)`. | `Personal` |
| `availability_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `availability status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `available_window` | `TSTZRANGE` | NO — Mandatory business field. | — | Stores available window for `worker availability`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |

### `gig.worker_list_entry` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `gig.worker_list_entry`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(tenant_id)`. | FK -> `organisation.organisation(tenant_id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `organisation_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(tenant_id)`. | FK -> `organisation.organisation(tenant_id)`, UNIQUE | Reference to the employer, university, or agency organisation. | `Internal` |
| `gig_worker_profile_id` | `UUID` | NO — Required foreign key referencing `gig.gig_worker_profile(id)`. | FK -> `gig.gig_worker_profile(id)`, UNIQUE | Foreign key linking `gig worker profile id` to `gig.gig_worker_profile(id)`. | `Personal` |
| `list_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, UNIQUE | Foreign key linking `list type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `note` | `VARCHAR(500)` | YES — Optional field; omitted when not applicable. | — | Stores note for `worker list entry`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |

---

## Schema `billing`

Commercial wallet ledgers (append-only), idempotent transactions, invoices, payments, and subscriptions.

### `billing.invoice` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (3):** `(subtotal >= (0)::numeric)`; `(tax_amount >= (0)::numeric)`; `(total_amount >= (0)::numeric)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `billing.invoice`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant(id)`. | FK -> `tenant.tenant(id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `invoice_number` | `VARCHAR(80)` | NO — Mandatory business field. | UNIQUE | Stores invoice number for `invoice`. | `Sensitive` |
| `invoice_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'invoice_status.issued'::text` | Foreign key linking `invoice status key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `subtotal` | `NUMERIC({'precision': 14, 'scale': 2})` | NO — Mandatory business field. | — | Stores subtotal for `invoice`. | `Internal` |
| `tax_amount` | `NUMERIC({'precision': 14, 'scale': 2})` | NO — Required value (defaults to `0`). | DEFAULT `0` | Stores tax amount for `invoice`. | `Sensitive` |
| `total_amount` | `NUMERIC({'precision': 14, 'scale': 2})` | NO — Mandatory business field. | — | Stores total amount for `invoice`. | `Sensitive` |
| `currency_code` | `CHAR(3)` | NO — Required foreign key referencing `master.currency(currency_code)`. | FK -> `master.currency(currency_code)` | ISO 4217 three-letter currency code. | `Sensitive` |
| `issued_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when issued occurred. | `Internal` |
| `due_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when due occurred. | `Internal` |

### `billing.payment_order` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(amount > (0)::numeric)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `billing.payment_order`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant(id)`. | FK -> `tenant.tenant(id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `provider_code` | `VARCHAR(60)` | NO — Required controlled lookup/status code. | UNIQUE | Stores provider code for `payment order`. | `Internal` |
| `provider_order_ref` | `VARCHAR(180)` | YES — Optional field; omitted when not applicable. | UNIQUE | Stores provider order ref for `payment order`. | `Internal` |
| `amount` | `NUMERIC({'precision': 14, 'scale': 2})` | NO — Mandatory business field. | — | Stores amount for `payment order`. | `Sensitive` |
| `currency_code` | `CHAR(3)` | NO — Required foreign key referencing `master.currency(currency_code)`. | FK -> `master.currency(currency_code)` | ISO 4217 three-letter currency code. | `Sensitive` |
| `payment_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'payment_status.created'::text` | Foreign key linking `payment status key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `idempotency_key` | `VARCHAR(160)` | NO — Required controlled lookup/status code. | UNIQUE | Caller-supplied deduplication key ensuring retries never create duplicate financial or workflow side effects. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |

### `billing.refund` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(amount > (0)::numeric)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `billing.refund`. | `Internal` |
| `payment_order_id` | `UUID` | NO — Required foreign key referencing `billing.payment_order(id)`. | FK -> `billing.payment_order(id)` | Foreign key linking `payment order id` to `billing.payment_order(id)`. | `Sensitive` |
| `amount` | `NUMERIC({'precision': 14, 'scale': 2})` | NO — Mandatory business field. | — | Stores amount for `refund`. | `Sensitive` |
| `currency_code` | `CHAR(3)` | NO — Required foreign key referencing `master.currency(currency_code)`. | FK -> `master.currency(currency_code)` | ISO 4217 three-letter currency code. | `Sensitive` |
| `refund_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'refund_status.requested'::text` | Foreign key linking `refund status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `provider_ref` | `VARCHAR(180)` | YES — Optional field; omitted when not applicable. | — | Stores provider ref for `refund`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |

### `billing.subscription_plan` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `(monthly_price >= (0)::numeric)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `billing.subscription_plan`. | `Internal` |
| `plan_code` | `VARCHAR(60)` | NO — Required controlled lookup/status code. | UNIQUE | Stores plan code for `subscription plan`. | `Internal` |
| `plan_name` | `VARCHAR(120)` | NO — Mandatory business field. | — | Stores plan name for `subscription plan`. | `Internal` |
| `monthly_price` | `NUMERIC({'precision': 14, 'scale': 2})` | NO — Mandatory business field. | — | Stores monthly price for `subscription plan`. | `Sensitive` |
| `currency_code` | `CHAR(3)` | NO — Required foreign key referencing `master.currency(currency_code)`. | FK -> `master.currency(currency_code)` | ISO 4217 three-letter currency code. | `Sensitive` |
| `entitlements` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Stores entitlements for `subscription plan`. | `Internal` |
| `is_active` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag indicating whether this record is currently active for selection. | `Internal` |

### `billing.wallet` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(available_balance >= (0)::numeric)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `billing.wallet`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `organisation.organisation(tenant_id)`. | FK -> `organisation.organisation(tenant_id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `owner_organisation_id` | `UUID` | YES — Optional relationship to `organisation.organisation(tenant_id)`. | FK -> `organisation.organisation(tenant_id)` | Foreign key linking `owner organisation id` to `organisation.organisation(tenant_id)`. | `Internal` |
| `currency_code` | `CHAR(3)` | NO — Required foreign key referencing `master.currency(currency_code)`. | FK -> `master.currency(currency_code)`, UNIQUE | ISO 4217 three-letter currency code. | `Sensitive` |
| `wallet_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'wallet_status.active'::text` | Foreign key linking `wallet status key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `available_balance` | `NUMERIC({'precision': 16, 'scale': 2})` | NO — Required value (defaults to `0`). | DEFAULT `0` | Stores available balance for `wallet`. | `Sensitive` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |

### `billing.wallet_ledger_entry` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (3):** `(amount <> (0)::numeric)`; `(balance_after >= (0)::numeric)`; `(request_hash ~ '^[0-9a-f]{64}$'::text)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `billing.wallet_ledger_entry`. | `Internal` |
| `wallet_id` | `UUID` | NO — Required foreign key referencing `billing.wallet(id)`. | FK -> `billing.wallet(id)`, UNIQUE | Foreign key linking `wallet id` to `billing.wallet(id)`. | `Sensitive` |
| `entry_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `entry type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `amount` | `NUMERIC({'precision': 16, 'scale': 2})` | NO — Mandatory business field. | — | Stores amount for `wallet ledger entry`. | `Sensitive` |
| `balance_after` | `NUMERIC({'precision': 16, 'scale': 2})` | NO — Mandatory business field. | — | Stores balance after for `wallet ledger entry`. | `Sensitive` |
| `idempotency_key` | `VARCHAR(160)` | NO — Required controlled lookup/status code. | UNIQUE | Caller-supplied deduplication key ensuring retries never create duplicate financial or workflow side effects. | `Internal` |
| `request_hash` | `CHAR(64)` | NO — Mandatory business field. | — | Stores request hash for `wallet ledger entry`. | `Sensitive` |
| `reference_type` | `VARCHAR(80)` | YES — Optional field; omitted when not applicable. | — | Stores reference type for `wallet ledger entry`. | `Internal` |
| `reference_id` | `VARCHAR(180)` | YES — Optional field; omitted when not applicable. | — | Stores reference id for `wallet ledger entry`. | `Internal` |
| `reversal_of_id` | `UUID` | YES — Optional relationship to `billing.wallet_ledger_entry(id)`. | FK -> `billing.wallet_ledger_entry(id)` | Foreign key linking `reversal of id` to `billing.wallet_ledger_entry(id)`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `created_by` | `UUID` | YES — `NULL` for system/automated actions or if the acting user is unlinked (`ON DELETE SET NULL`). | FK -> `identity.user_account(id)` | User account that created this record (`NULL` if system-generated). | `Personal` |

---

## Schema `licensing`

Tenant feature entitlements, seat allocations, and registered device limits.

### `licensing.licence` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `(maximum_users > 0)`; `(maximum_devices_per_user > 0)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, UNIQUE, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `licensing.licence`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant(id)`. | FK -> `tenant.tenant(id)`, UNIQUE | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `plan_id` | `UUID` | NO — Required foreign key referencing `billing.subscription_plan(id)`. | FK -> `billing.subscription_plan(id)` | Foreign key linking `plan id` to `billing.subscription_plan(id)`. | `Internal` |
| `licence_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'licence_status.active'::text` | Foreign key linking `licence status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `maximum_users` | `INTEGER` | NO — Mandatory business field. | — | Stores maximum users for `licence`. | `Internal` |
| `maximum_devices_per_user` | `INTEGER` | NO — Required value (defaults to `2`). | DEFAULT `2` | Stores maximum devices per user for `licence`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |

### `licensing.registered_device` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `licensing.registered_device`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `device_fingerprint_hash` | `CHAR(64)` | NO — Mandatory business field. | UNIQUE | Stores device fingerprint hash for `registered device`. | `Sensitive` |
| `device_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `device type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `device_name` | `VARCHAR(160)` | YES — Optional field; omitted when not applicable. | — | Stores device name for `registered device`. | `Internal` |
| `first_seen_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when first seen occurred. | `Internal` |
| `last_seen_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when last seen occurred. | `Internal` |
| `revoked_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when revoked occurred. | `Internal` |

### `licensing.seat_allocation` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((released_at IS NULL) OR (released_at >= allocated_at))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `licensing.seat_allocation`. | `Internal` |
| `tenant_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `licence_id` | `UUID` | NO — Required foreign key referencing `licensing.licence(tenant_id)`. | FK -> `licensing.licence(tenant_id)`, UNIQUE | Foreign key linking `licence id` to `licensing.licence(tenant_id)`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `tenant.tenant_membership(user_account_id)`. | FK -> `tenant.tenant_membership(user_account_id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `allocated_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when allocated occurred. | `Internal` |
| `released_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when released occurred. | `Internal` |
| `allocated_by` | `UUID` | YES — Optional relationship to `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `allocated by` to `identity.user_account(id)`. | `Internal` |

### `licensing.subscription_period` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(period_end > period_start)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `licensing.subscription_period`. | `Internal` |
| `licence_id` | `UUID` | NO — Required foreign key referencing `licensing.licence(id)`. | FK -> `licensing.licence(id)` | Foreign key linking `licence id` to `licensing.licence(id)`. | `Internal` |
| `period_start` | `TIMESTAMPTZ` | NO — Mandatory business field. | — | Stores period start for `subscription period`. | `Internal` |
| `period_end` | `TIMESTAMPTZ` | NO — Mandatory business field. | — | Stores period end for `subscription period`. | `Internal` |
| `period_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'subscription_period_status.active'::text` | Foreign key linking `period status key` to `master.lookup_value(lookup_key)`. | `Internal` |

### `licensing.user_session` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `licensing.user_session`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `registered_device_id` | `UUID` | NO — Required foreign key referencing `licensing.registered_device(id)`. | FK -> `licensing.registered_device(id)` | Foreign key linking `registered device id` to `licensing.registered_device(id)`. | `Internal` |
| `tenant_id` | `UUID` | YES — `NULL` for platform-wide/global records not owned by a single tenant. | FK -> `tenant.tenant(id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `started_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when started occurred. | `Internal` |
| `last_activity_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when last activity occurred. | `Internal` |
| `ended_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when ended occurred. | `Internal` |
| `end_reason_key` | `TEXT` | YES — Optional relationship to `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `end reason key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `ip_address` | `INET` | YES — Optional field; omitted when not applicable. | — | Stores ip address for `user session`. | `Sensitive` |
| `user_agent` | `VARCHAR(500)` | YES — Optional field; omitted when not applicable. | — | Stores user agent for `user session`. | `Internal` |

---

## Schema `communication`

Notification templates, user preferences, outbox messages, and delivery tracking.

### `communication.notification_delivery` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `communication.notification_delivery`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `notification_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `notification type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `channel_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)` | Foreign key linking `channel key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `delivery_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'notification_delivery_status.queued'::text` | Foreign key linking `delivery status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `provider_code` | `VARCHAR(80)` | YES — Optional field; omitted when not applicable. | — | Stores provider code for `notification delivery`. | `Internal` |
| `provider_message_ref` | `VARCHAR(180)` | YES — Optional field; omitted when not applicable. | — | Stores provider message ref for `notification delivery`. | `Internal` |
| `template_key` | `VARCHAR(120)` | YES — Optional field; omitted when not applicable. | — | Controlled vocabulary key from `master.lookup_value` representing template. | `Internal` |
| `payload_metadata` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Stores payload metadata for `notification delivery`. | `Internal` |
| `queued_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when queued occurred. | `Internal` |
| `sent_at` | `TIMESTAMPTZ` | YES — Event timestamp; `NULL` until the milestone occurs. | — | UTC timestamp recording when sent occurred. | `Internal` |
| `delivered_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when delivered occurred. | `Internal` |
| `failed_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when failed occurred. | `Internal` |
| `failure_code` | `VARCHAR(120)` | YES — Optional field; omitted when not applicable. | — | Stores failure code for `notification delivery`. | `Internal` |
| `retain_until` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | Stores retain until for `notification delivery`. | `Internal` |

### `communication.notification_preference` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `communication.notification_preference`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `notification_type_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, UNIQUE | Foreign key linking `notification type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `channel_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, UNIQUE | Foreign key linking `channel key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `is_enabled` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag controlling or indicating whether is enabled. | `Internal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |

---

## Schema `integration`

External webhook endpoints, inbound/outbound sync jobs, and API integration logs.

### `integration.external_record_map` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((sync_direction)::text = ANY ((ARRAY['inbound'::character varying, 'outbound'::character varying, 'bidirectional'::character varying])::text[]))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `integration.external_record_map`. | `Internal` |
| `source_system` | `VARCHAR(80)` | NO — Mandatory business field. | UNIQUE | Stores source system for `external record map`. | `Internal` |
| `entity_type` | `VARCHAR(80)` | NO — Mandatory business field. | UNIQUE | Stores entity type for `external record map`. | `Internal` |
| `source_record_id` | `VARCHAR(180)` | NO — Mandatory business field. | UNIQUE | Stores source record id for `external record map`. | `Internal` |
| `internal_record_id` | `UUID` | NO — Mandatory business field. | UNIQUE | Stores internal record id for `external record map`. | `Internal` |
| `sync_direction` | `VARCHAR(20)` | NO — Mandatory business field. | — | Stores sync direction for `external record map`. | `Internal` |
| `source_updated_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when source updated occurred. | `Internal` |
| `last_synced_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when last synced occurred. | `Internal` |
| `source_payload_hash` | `CHAR(64)` | YES — Optional field; omitted when not applicable. | — | Stores source payload hash for `external record map`. | `Sensitive` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |

### `integration.inbox_event` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `integration.inbox_event`. | `Internal` |
| `provider_code` | `VARCHAR(80)` | NO — Required controlled lookup/status code. | UNIQUE | Stores provider code for `inbox event`. | `Internal` |
| `provider_event_id` | `VARCHAR(180)` | NO — Mandatory business field. | UNIQUE | Stores provider event id for `inbox event`. | `Internal` |
| `event_type` | `VARCHAR(120)` | NO — Mandatory business field. | — | Stores event type for `inbox event`. | `Internal` |
| `payload_hash` | `CHAR(64)` | NO — Mandatory business field. | — | Stores payload hash for `inbox event`. | `Sensitive` |
| `payload` | `JSONB` | NO — Mandatory business field. | — | Stores payload for `inbox event`. | `Internal` |
| `inbox_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'inbox_status.received'::text` | Foreign key linking `inbox status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `received_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when received occurred. | `Internal` |
| `processed_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when processed occurred. | `Internal` |
| `last_error` | `VARCHAR(1000)` | YES — Optional field; omitted when not applicable. | — | Stores last error for `inbox event`. | `Internal` |

### `integration.outbox_event` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `(attempt_count >= 0)`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `integration.outbox_event`. | `Internal` |
| `aggregate_type` | `VARCHAR(100)` | NO — Mandatory business field. | — | Stores aggregate type for `outbox event`. | `Internal` |
| `aggregate_id` | `VARCHAR(180)` | NO — Mandatory business field. | — | Stores aggregate id for `outbox event`. | `Internal` |
| `event_type` | `VARCHAR(120)` | NO — Mandatory business field. | — | Stores event type for `outbox event`. | `Internal` |
| `idempotency_key` | `VARCHAR(180)` | NO — Required controlled lookup/status code. | UNIQUE | Caller-supplied deduplication key ensuring retries never create duplicate financial or workflow side effects. | `Internal` |
| `payload` | `JSONB` | NO — Mandatory business field. | — | Stores payload for `outbox event`. | `Internal` |
| `outbox_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'outbox_status.pending'::text` | Foreign key linking `outbox status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `available_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when available occurred. | `Internal` |
| `attempt_count` | `INTEGER` | NO — Required value (defaults to `0`). | DEFAULT `0` | Aggregate counter tracking the number of attempt. | `Internal` |
| `locked_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when locked occurred. | `Internal` |
| `processed_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when processed occurred. | `Internal` |
| `last_error` | `VARCHAR(1000)` | YES — Optional field; omitted when not applicable. | — | Stores last error for `outbox event`. | `Internal` |

### `integration.sync_conflict` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `integration.sync_conflict`. | `Internal` |
| `source_system` | `VARCHAR(80)` | NO — Mandatory business field. | — | Stores source system for `sync conflict`. | `Internal` |
| `entity_type` | `VARCHAR(80)` | NO — Mandatory business field. | — | Stores entity type for `sync conflict`. | `Internal` |
| `source_record_id` | `VARCHAR(180)` | NO — Mandatory business field. | — | Stores source record id for `sync conflict`. | `Internal` |
| `internal_record_id` | `UUID` | YES — Optional field; omitted when not applicable. | — | Stores internal record id for `sync conflict`. | `Internal` |
| `conflict_type` | `VARCHAR(80)` | NO — Mandatory business field. | — | Stores conflict type for `sync conflict`. | `Internal` |
| `source_payload` | `JSONB` | NO — Mandatory business field. | — | Stores source payload for `sync conflict`. | `Internal` |
| `internal_snapshot` | `JSONB` | NO — Mandatory business field. | — | Stores internal snapshot for `sync conflict`. | `Internal` |
| `resolution_code` | `VARCHAR(80)` | YES — Optional field; omitted when not applicable. | — | Stores resolution code for `sync conflict`. | `Internal` |
| `resolved_by` | `UUID` | YES — Optional relationship to `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `resolved by` to `identity.user_account(id)`. | `Internal` |
| `detected_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when detected occurred. | `Internal` |
| `resolved_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when resolved occurred. | `Internal` |

### `integration.sync_event` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `BIGINT` | NO — Primary key; uniquely identifies every row. | PK, IDENTITY | Surrogate `BIGINT` primary key for `integration.sync_event`. | `Internal` |
| `source_system` | `VARCHAR(80)` | NO — Mandatory business field. | — | Stores source system for `sync event`. | `Internal` |
| `entity_type` | `VARCHAR(80)` | NO — Mandatory business field. | — | Stores entity type for `sync event`. | `Internal` |
| `source_record_id` | `VARCHAR(180)` | YES — Optional field; omitted when not applicable. | — | Stores source record id for `sync event`. | `Internal` |
| `direction` | `VARCHAR(20)` | NO — Mandatory business field. | — | Stores direction for `sync event`. | `Internal` |
| `outcome_code` | `VARCHAR(60)` | NO — Required controlled lookup/status code. | — | Stores outcome code for `sync event`. | `Internal` |
| `occurred_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `details` | `JSONB` | NO — Required value (defaults to `'{}'::jsonb`). | DEFAULT `'{}'::jsonb` | Stores details for `sync event`. | `Internal` |

---

## Schema `analytics`

Read-optimized reporting views and pre-aggregated pipeline/marketplace metrics.

### `analytics.v_application_pipeline` (VIEW)

- **Security:** VIEW (inherits underlying RLS)

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `tenant_id` | `UUID` | YES — `NULL` for platform-wide/global records not owned by a single tenant. | — | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `job_requirement_id` | `UUID` | YES — Optional field; omitted when not applicable. | — | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `title` | `VARCHAR(200)` | YES — Optional field; omitted when not applicable. | — | Stores title for `v application pipeline`. | `Internal` |
| `application_status_key` | `TEXT` | YES — Optional field; omitted when not applicable. | — | Controlled vocabulary key from `master.lookup_value` representing application status. | `Internal` |
| `application_count` | `BIGINT` | YES — Optional field; omitted when not applicable. | — | Aggregate counter tracking the number of application. | `Internal` |
| `first_application_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when first application occurred. | `Internal` |
| `latest_application_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when latest application occurred. | `Internal` |

### `analytics.v_gig_request_capacity` (VIEW)

- **Security:** VIEW (inherits underlying RLS)

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `tenant_id` | `UUID` | YES — `NULL` for platform-wide/global records not owned by a single tenant. | — | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `gig_request_id` | `UUID` | YES — Optional field; omitted when not applicable. | — | Stores gig request id for `v gig request capacity`. | `Internal` |
| `title` | `VARCHAR(200)` | YES — Optional field; omitted when not applicable. | — | Stores title for `v gig request capacity`. | `Internal` |
| `capacity` | `INTEGER` | YES — Optional field; omitted when not applicable. | — | Maximum number of concurrent workers allowed for this gig request. | `Personal` |
| `accepted_count` | `INTEGER` | YES — Optional field; omitted when not applicable. | — | Current count of accepted gig workers, kept consistent with `capacity` in the same transaction. | `Internal` |
| `remaining_capacity` | `INTEGER` | YES — Optional field; omitted when not applicable. | — | Stores remaining capacity for `v gig request capacity`. | `Personal` |
| `request_status_key` | `TEXT` | YES — Optional field; omitted when not applicable. | — | Controlled vocabulary key from `master.lookup_value` representing request status. | `Internal` |
| `start_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when start occurred. | `Internal` |
| `end_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when end occurred. | `Internal` |

### `analytics.v_job_funnel` (VIEW)

- **Security:** VIEW (inherits underlying RLS)

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `tenant_id` | `UUID` | YES — `NULL` for platform-wide/global records not owned by a single tenant. | — | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `job_requirement_id` | `UUID` | YES — Optional field; omitted when not applicable. | — | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `total_applications` | `BIGINT` | YES — Optional field; omitted when not applicable. | — | Stores total applications for `v job funnel`. | `Internal` |
| `shortlisted` | `BIGINT` | YES — Optional field; omitted when not applicable. | — | Stores shortlisted for `v job funnel`. | `Internal` |
| `interviews` | `BIGINT` | YES — Optional field; omitted when not applicable. | — | Stores interviews for `v job funnel`. | `Internal` |
| `offers` | `BIGINT` | YES — Optional field; omitted when not applicable. | — | Stores offers for `v job funnel`. | `Internal` |
| `joined` | `BIGINT` | YES — Optional field; omitted when not applicable. | — | Stores joined for `v job funnel`. | `Internal` |

---

## Schema `support`

Customer support tickets, messages, and escalation metadata.

### `support.faq_article` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `support.faq_article`. | `Internal` |
| `article_key` | `VARCHAR(120)` | NO — Required controlled lookup/status code. | UNIQUE | Controlled vocabulary key from `master.lookup_value` representing article. | `Internal` |
| `language_code` | `VARCHAR(15)` | NO — Required controlled lookup/status code. | DEFAULT `'en'::character varying` | Stores language code for `faq article`. | `Internal` |
| `title` | `VARCHAR(240)` | NO — Mandatory business field. | — | Stores title for `faq article`. | `Internal` |
| `body_markdown` | `TEXT` | NO — Mandatory business field. | — | Stores body markdown for `faq article`. | `Internal` |
| `is_published` | `BOOLEAN` | NO — Required value (defaults to `false`). | DEFAULT `false` | Boolean flag controlling or indicating whether is published. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |

### `support.support_ticket` (BASE TABLE)

- **Security:** RLS: Enabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `support.support_ticket`. | `Internal` |
| `tenant_id` | `UUID` | YES — `NULL` for platform-wide/global records not owned by a single tenant. | FK -> `tenant.tenant(id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `requester_user_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `requester user id` to `identity.user_account(id)`. | `Internal` |
| `subject` | `VARCHAR(200)` | NO — Mandatory business field. | — | Stores subject for `support ticket`. | `Internal` |
| `description` | `TEXT` | NO — Mandatory business field. | — | Stores description for `support ticket`. | `Internal` |
| `ticket_status_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'ticket_status.open'::text` | Foreign key linking `ticket status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `priority_key` | `TEXT` | NO — Required foreign key referencing `master.lookup_value(lookup_key)`. | FK -> `master.lookup_value(lookup_key)`, DEFAULT `'support_priority.normal'::text` | Foreign key linking `priority key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `assigned_to_user_id` | `UUID` | YES — Optional relationship to `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `assigned to user id` to `identity.user_account(id)`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `updated_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was last modified. | `Internal` |
| `resolved_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when resolved occurred. | `Internal` |

---

## Schema `community`

Community forums, posts, reactions, and peer engagement.

### `community.community_post` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((visibility_code)::text = ANY ((ARRAY['public'::character varying, 'tenant'::character varying, 'private'::character varying])::text[]))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `community.community_post`. | `Internal` |
| `author_user_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)` | Foreign key linking `author user id` to `identity.user_account(id)`. | `Internal` |
| `tenant_id` | `UUID` | YES — `NULL` for platform-wide/global records not owned by a single tenant. | FK -> `tenant.tenant(id)` | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `language_code` | `VARCHAR(15)` | NO — Required controlled lookup/status code. | DEFAULT `'en'::character varying` | Stores language code for `community post`. | `Internal` |
| `body` | `TEXT` | NO — Mandatory business field. | — | Stores body for `community post`. | `Internal` |
| `visibility_code` | `VARCHAR(30)` | NO — Required controlled lookup/status code. | DEFAULT `'public'::character varying` | Stores visibility code for `community post`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |
| `edited_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when edited occurred. | `Internal` |
| `removed_at` | `TIMESTAMPTZ` | YES — Optional field; omitted when not applicable. | — | UTC timestamp recording when removed occurred. | `Internal` |

### `community.community_reaction` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((reaction_code)::text = ANY ((ARRAY['like'::character varying, 'helpful'::character varying, 'celebrate'::character varying, 'insightful'::character varying])::text[]))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `community.community_reaction`. | `Internal` |
| `post_id` | `UUID` | NO — Required foreign key referencing `community.community_post(id)`. | FK -> `community.community_post(id)`, UNIQUE | Foreign key linking `post id` to `community.community_post(id)`. | `Internal` |
| `user_account_id` | `UUID` | NO — Required foreign key referencing `identity.user_account(id)`. | FK -> `identity.user_account(id)`, UNIQUE | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `reaction_code` | `VARCHAR(30)` | NO — Required controlled lookup/status code. | UNIQUE | Stores reaction code for `community reaction`. | `Internal` |
| `created_at` | `TIMESTAMPTZ` | NO — Required system audit timestamp (defaults to `now()`). | DEFAULT `now()` | UTC timestamp when the record was first created. | `Internal` |

---

## Schema `learning`

Learning courses, enrollments, assessments, and micro-credentials.

### `learning.course_catalog` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `learning.course_catalog`. | `Internal` |
| `provider_code` | `VARCHAR(80)` | YES — Optional field; omitted when not applicable. | UNIQUE | Stores provider code for `course catalog`. | `Internal` |
| `external_course_id` | `VARCHAR(180)` | YES — Populated only when linked to an external IdP or third-party integration. | UNIQUE | Stores external course id for `course catalog`. | `Internal` |
| `course_name` | `VARCHAR(220)` | NO — Mandatory business field. | — | Stores course name for `course catalog`. | `Internal` |
| `course_url` | `VARCHAR(500)` | YES — Optional field; omitted when not applicable. | — | Stores course url for `course catalog`. | `Internal` |
| `language_code` | `VARCHAR(15)` | NO — Required controlled lookup/status code. | DEFAULT `'en'::character varying` | Stores language code for `course catalog`. | `Internal` |
| `skill_id` | `UUID` | YES — Optional relationship to `master.skill(id)`. | FK -> `master.skill(id)` | Foreign key linking `skill id` to `master.skill(id)`. | `Internal` |
| `is_active` | `BOOLEAN` | NO — Required value (defaults to `true`). | DEFAULT `true` | Boolean flag indicating whether this record is currently active for selection. | `Internal` |

### `learning.course_enrolment` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `((enrolment_status)::text = ANY ((ARRAY['enrolled'::character varying, 'in_progress'::character varying, 'completed'::character varying, 'withdrawn'::character varying])::text[]))`; `((completed_at IS NULL) OR (completed_at >= enrolled_at))`

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `id` | `UUID` | NO — Primary key; uniquely identifies every row. | PK, DEFAULT `gen_random_uuid()` | Surrogate `UUID` primary key for `learning.course_enrolment`. | `Internal` |
| `candidate_profile_id` | `UUID` | NO — Required foreign key referencing `profile.candidate_profile(id)`. | FK -> `profile.candidate_profile(id)`, UNIQUE | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `course_id` | `UUID` | NO — Required foreign key referencing `learning.course_catalog(id)`. | FK -> `learning.course_catalog(id)`, UNIQUE | Foreign key linking `course id` to `learning.course_catalog(id)`. | `Internal` |
| `enrolment_status` | `VARCHAR(40)` | NO — Mandatory business field. | — | Stores enrolment status for `course enrolment`. | `Internal` |
| `enrolled_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when enrolled occurred. | `Internal` |
| `completed_at` | `TIMESTAMPTZ` | YES — Lifecycle end timestamp; `NULL` while still active/open. | — | UTC timestamp recording when completed occurred. | `Internal` |
| `certificate_reference` | `VARCHAR(240)` | YES — Optional field; omitted when not applicable. | — | Stores certificate reference for `course enrolment`. | `Internal` |

---

## Schema `public`

Migration ledger (tal_schema_migration) tracking applied immutable SQL versions and SHA-256 checksums.

### `public.tal_schema_migration` (BASE TABLE)

- **Security:** RLS: Disabled

| Column | Type | Nullable & Reason | Keys / Constraints | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- |
| `version` | `VARCHAR(20)` | NO — Primary key; uniquely identifies every row. | PK | Immutable migration version identifier (e.g., `V001`, `V019`). | `Internal` |
| `file_name` | `TEXT` | NO — Mandatory business field. | — | Stores file name for `tal schema migration`. | `Internal` |
| `checksum` | `CHAR(64)` | NO — Mandatory business field. | — | SHA-256 hex digest of the migration SQL file used to detect post-apply edits. | `Internal` |
| `installed_at` | `TIMESTAMPTZ` | NO — Required value (defaults to `now()`). | DEFAULT `now()` | UTC timestamp recording when installed occurred. | `Internal` |
