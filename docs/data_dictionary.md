# Talentra Database Data Dictionary

> Generated from checked-in ERD metadata and schema SQL (schema bundle: V001 to V019; repository migrations: V001 to V030).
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
- V030 adds the India prefix check on accounts and candidate phone contacts. The historical column inventory predates `profile.candidate_contact.phone_country_code` and `row_version`. Verify the migration ledger before relying on those fields.
- Nullable reasons and sensitivity labels are generated using column metadata and naming heuristics. They are present for each documented column, but a domain owner must review their meaning; generated annotations are not proof of policy compliance.

## Rules and Analytics

### Domain rule catalog

| Rule | Invariant | Enforcement | Evidence |
| --- | --- | --- | --- |
| Canonical person-owned candidate profile | A user has at most one canonical candidate profile; university and employer data stays tenant-owned. | Database constraint and tenant model | profile.candidate_profile.user_account_id UNIQUE; tenant_id-scoped workspace tables |
| One canonical application per hiring relationship | Applications belong to the job-owning tenant. University visibility uses explicit candidate-approved grants, not duplicate application rows. | Foreign keys, uniqueness, RLS, and workflow policy | recruitment.application; application_visibility_grant; migrations V002-V003, V015 |
| Recruiter job scope | Recruiter access to job and candidate pipeline data requires an active assignment to that job. | RLS policy plus backend authorization | recruitment.job_team_member; migrations V007, V009 |
| Consultant candidate access | Candidate submissions require an accepted sourcing engagement; candidate blocks must deny access. | Workflow trigger, grants, and backend policy | sourcing.consultant_engagement; sourcing.sourced_candidate; migrations V009, V011 |
| Gig capacity and worker conflicts | Acceptances lock the request and update capacity atomically; an assigned worker cannot have overlapping active time windows. | Workflow function and GiST exclusion constraint | gig.accept_gig_application(); gig.gig_assignment; migrations V004, V017, V020 |
| Wallet history and idempotency | Wallet changes use idempotency keys and append-only ledger entries; each entry currency must match its wallet, and corrections use compensating entries. | Transactional functions, append-only trigger, and composite currency foreign key | billing.wallet_ledger_entry; billing.debit_wallet(); migrations V005, V010, V016, V023-V024 |
| Subscription periods do not overlap | Active subscription periods for a licence are prevented from overlapping. | GiST exclusion constraint | licensing.subscription_period; migration V005 |
| Campus records stay tenant-scoped | Campus records are scoped to a university tenant; linked jobs retain their employer owner, and placement eligibility requires an active affiliation, live placement-purpose consent, and no candidate block. | Composite foreign keys, authorization trigger, and RLS policies | campus schema; migrations V021-V023 |
| Job and gig lifecycle transitions | Job updates require the next row version and a legal status transition; gig assignments allow only legal transitions, release capacity on cancellation, and may be rated only after completion. | Optimistic-lock and lifecycle triggers | recruitment.job_requirement; gig.gig_assignment; gig.gig_rating; migrations V023-V024 |
| India phone format | For country code IN, phone values must use E.164 with the +91 dialing prefix. IN is the ISO country code, not the dialing prefix. | V030 adds checks for declared India numbers on accounts and candidate phone contacts. The earlier ERD snapshot predates this change. | identity.user_account.phone_country_code, phone_e164; profile.candidate_contact.contact_value |

### Analytics

The interactive HTML is a static catalog with illustrative synthetic sample values; it does not connect to a database or calculate live business totals. Copy the read-only SQL examples in the HTML and run them against a database to analyze its current rows; query results remain subject to the caller's RLS and grants.
The HTML table inspector shows captured schema metadata only. Row counts and disk size are marked unavailable because the page does not connect to a live database.

| View | Purpose | Measures |
| --- | --- | --- |
| `analytics.v_job_funnel` | Application volume and shortlist, interview, offer, and join counts by tenant and job. | `total_applications, shortlisted, interviews, offers, joined` |
| `analytics.v_application_pipeline` | Application counts by job and status, with first and latest submission timestamps. | `application_count, first_application_at, latest_application_at` |
| `analytics.v_gig_request_capacity` | Gig request state, time window, capacity, accepted workers, and remaining capacity. | `capacity, accepted_count, remaining_capacity` |

> **Snapshot coverage:** column details come from schema bundle V001 to V019; repository migrations currently run through V001 to V030. Refresh the ERD snapshot before treating objects added after the bundle as covered.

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

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `master` | `country` | `country_code` | `CHAR(2)` | NO | — | PK | — | — | — | IN | ISO 3166-1 alpha-2 two-letter country code. | `Public` |
| `master` | `country` | `country_name` | `VARCHAR(150)` | NO | — | — | — | — | — | India | Stores country name for `country`. | `Public` |
| `master` | `country` | `default_currency_code` | `CHAR(3)` | YES | — | FK | master.currency(currency_code) | RESTRICT | — | CSE | Foreign key linking `default currency code` to `master.currency(currency_code)`. | `Public` |
| `master` | `country` | `is_active` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag indicating whether this record is currently active for selection. | `Public` |

### `master.currency` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((minor_unit >= 0) AND (minor_unit <= 4))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `master` | `currency` | `currency_code` | `CHAR(3)` | NO | — | PK | — | — | — | INR | ISO 4217 three-letter currency code. | `Public` |
| `master` | `currency` | `currency_name` | `VARCHAR(100)` | NO | — | — | — | — | — | Indian Rupee | Stores currency name for `currency`. | `Public` |
| `master` | `currency` | `minor_unit` | `SMALLINT` | NO | 2 | DEFAULT `2` | — | — | ((minor_unit >= 0) AND (minor_unit <= 4)) | 1 | Stores minor unit for `currency`. | `Public` |
| `master` | `currency` | `is_active` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag indicating whether this record is currently active for selection. | `Public` |

### `master.lookup_translation` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `master` | `lookup_translation` | `lookup_key` | `TEXT` | NO | — | PK, FK | master.lookup_value(lookup_key) | RESTRICT | — | application_status.applied | Canonical composite lookup identifier (`<domain_code>.<code>`). | `Public` |
| `master` | `lookup_translation` | `language_code` | `VARCHAR(15)` | NO | — | — | — | — | — | en | Stores language code for `lookup translation`. | `Public` |
| `master` | `lookup_translation` | `display_name` | `VARCHAR(150)` | NO | — | — | — | — | — | Aarav Narayan (synthetic) | Stores display name for `lookup translation`. | `Personal` |
| `master` | `lookup_translation` | `description` | `VARCHAR(500)` | YES | — | — | — | — | — | Synthetic example for a backend hiring workflow. | Stores description for `lookup translation`. | `Public` |

### `master.lookup_value` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `(lookup_key = (((domain_code)::text || '.'::text) || (code)::text))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `master` | `lookup_value` | `lookup_key` | `TEXT` | NO | — | PK | — | — | (lookup_key = (((domain_code)::text \|\| '.'::text) \|\| (code)::text)) | application_status.applied | Canonical composite lookup identifier (`<domain_code>.<code>`). | `Public` |
| `master` | `lookup_value` | `domain_code` | `VARCHAR(60)` | NO | — | UNIQUE (domain_code, code) | — | — | (lookup_key = (((domain_code)::text \|\| '.'::text) \|\| (code)::text)) | CSE | Stores domain code for `lookup value`. | `Public` |
| `master` | `lookup_value` | `code` | `VARCHAR(80)` | NO | — | UNIQUE (domain_code, code) | — | — | (lookup_key = (((domain_code)::text \|\| '.'::text) \|\| (code)::text)) | applied | Stores code for `lookup value`. | `Public` |
| `master` | `lookup_value` | `sort_order` | `INTEGER` | NO | 0 | DEFAULT `0` | — | — | — | 1 | Stores sort order for `lookup value`. | `Public` |
| `master` | `lookup_value` | `is_active` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag indicating whether this record is currently active for selection. | `Public` |

### `master.skill` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `master` | `skill` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `master.skill`. | `Public` |
| `master` | `skill` | `skill_code` | `VARCHAR(80)` | NO | — | UNIQUE | — | — | — | CSE | Stores skill code for `skill`. | `Public` |
| `master` | `skill` | `canonical_name` | `VARCHAR(150)` | NO | — | — | — | — | — | Python | Stores canonical name for `skill`. | `Public` |
| `master` | `skill` | `category_code` | `VARCHAR(50)` | YES | — | — | — | — | — | CSE | Stores category code for `skill`. | `Public` |
| `master` | `skill` | `is_active` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag indicating whether this record is currently active for selection. | `Public` |
| `master` | `skill` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Public` |

### `master.skill_alias` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `master` | `skill_alias` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `master.skill_alias`. | `Public` |
| `master` | `skill_alias` | `skill_id` | `UUID` | NO | — | FK, UNIQUE (skill_id, alias_text, language_code) | master.skill(id) | CASCADE | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `skill id` to `master.skill(id)`. | `Public` |
| `master` | `skill_alias` | `alias_text` | `VARCHAR(150)` | NO | — | UNIQUE (skill_id, alias_text, language_code) | — | — | — | Python 3 | Stores alias text for `skill alias`. | `Public` |
| `master` | `skill_alias` | `language_code` | `VARCHAR(15)` | NO | 'en'::character varying | UNIQUE (skill_id, alias_text, language_code), DEFAULT `'en'::character varying` | — | — | — | en | Stores language code for `skill alias`. | `Public` |

---

## Schema `identity`

Global person/user accounts and external OIDC/IdP authentication subject mappings.

### `identity.consent_record` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((revoked_at IS NULL) OR (revoked_at >= captured_at))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `identity` | `consent_record` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `identity.consent_record`. | `Internal` |
| `identity` | `consent_record` | `user_account_id` | `UUID` | NO | — | FK | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `identity` | `consent_record` | `purpose_code` | `VARCHAR(100)` | NO | — | — | — | — | — | CSE | Stores purpose code for `consent record`. | `Internal` |
| `identity` | `consent_record` | `jurisdiction_country_code` | `CHAR(2)` | YES | — | FK | master.country(country_code) | NO ACTION | — | CSE | Foreign key linking `jurisdiction country code` to `master.country(country_code)`. | `Internal` |
| `identity` | `consent_record` | `policy_version` | `VARCHAR(80)` | NO | — | — | — | — | — | privacy-notice-2026-01 | Stores policy version for `consent record`. | `Internal` |
| `identity` | `consent_record` | `consented` | `BOOLEAN` | NO | — | — | — | — | — | true | Stores consented for `consent record`. | `Internal` |
| `identity` | `consent_record` | `captured_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | ((revoked_at IS NULL) OR (revoked_at >= captured_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when captured occurred. | `Internal` |
| `identity` | `consent_record` | `revoked_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((revoked_at IS NULL) OR (revoked_at >= captured_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when revoked occurred. | `Internal` |
| `identity` | `consent_record` | `capture_channel` | `VARCHAR(80)` | YES | — | — | — | — | — | web_signup | Stores capture channel for `consent record`. | `Internal` |
| `identity` | `consent_record` | `evidence_reference` | `VARCHAR(180)` | YES | — | — | — | — | — | consent-record/synthetic-0001 | Stores evidence reference for `consent record`. | `Internal` |
| `identity` | `consent_record` | `metadata` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `identity.identity_verification` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `identity` | `identity_verification` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `identity.identity_verification`. | `Internal` |
| `identity` | `identity_verification` | `user_account_id` | `UUID` | NO | — | FK | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `identity` | `identity_verification` | `provider_code` | `VARCHAR(80)` | NO | — | UNIQUE (provider_code, provider_subject_token) | — | — | — | CSE | Stores provider code for `identity verification`. | `Internal` |
| `identity` | `identity_verification` | `verification_type` | `VARCHAR(80)` | NO | — | — | — | — | — | email | Stores verification type for `identity verification`. | `Internal` |
| `identity` | `identity_verification` | `provider_subject_token` | `VARCHAR(255)` | NO | — | UNIQUE (provider_code, provider_subject_token) | — | — | — | [redacted synthetic value] | Stores provider subject token for `identity verification`. | `Sensitive` |
| `identity` | `identity_verification` | `verification_status_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | verification_status.verified | Foreign key linking `verification status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `identity` | `identity_verification` | `verified_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when verified occurred. | `Internal` |
| `identity` | `identity_verification` | `expires_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when expires occurred. | `Internal` |
| `identity` | `identity_verification` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `identity` | `identity_verification` | `metadata` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `identity.user_account` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (3):** `((email IS NULL) OR ((email)::text = lower((email)::text)))`; `((phone_e164 IS NULL) OR ((phone_e164)::text ~ '^\+[1-9][0-9]{7,14}$'::text))`; `((external_auth_issuer IS NULL) = (external_auth_subject IS NULL))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `identity` | `user_account` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `identity.user_account`. | `Internal` |
| `identity` | `user_account` | `external_auth_issuer` | `VARCHAR(200)` | YES | — | UNIQUE (external_auth_issuer, external_auth_subject) | — | — | ((external_auth_issuer IS NULL) = (external_auth_subject IS NULL)) | https://idp.example.invalid/issuer | OIDC/IdP issuer URL (`iss` claim) for federated authentication. | `Internal` |
| `identity` | `user_account` | `external_auth_subject` | `VARCHAR(255)` | YES | — | UNIQUE (external_auth_issuer, external_auth_subject) | — | — | ((external_auth_issuer IS NULL) = (external_auth_subject IS NULL)) | [redacted synthetic value] | OIDC/IdP subject identifier (`sub` claim) mapped to this user account. | `Sensitive` |
| `identity` | `user_account` | `email` | `VARCHAR(254)` | YES | — | UNIQUE | — | — | ((email IS NULL) OR ((email)::text = lower((email)::text))) | candidate@example.invalid | Normalized lowercase email address. | `Personal` |
| `identity` | `user_account` | `phone_e164` | `VARCHAR(16)` | YES | — | UNIQUE | — | — | ((phone_e164 IS NULL) OR ((phone_e164)::text ~ '^\+[1-9][0-9]{7,14}$'::text)) | +91XXXXXXXXXX (synthetic format) | Phone number in E.164 international format (`+<country><number>`); when the associated country is `IN`, policy requires the `+91` prefix. | `Personal` |
| `identity` | `user_account` | `phone_country_code` | `CHAR(2)` | YES | — | — | — | — | — | IN | ISO 3166-1 alpha-2 country code associated with the phone number (for India use `IN`; the phone number itself uses the `+91` dialing prefix). | `Personal` |
| `identity` | `user_account` | `preferred_language` | `VARCHAR(15)` | NO | 'en'::character varying | DEFAULT `'en'::character varying` | — | — | — | en | Stores preferred language for `user account`. | `Internal` |
| `identity` | `user_account` | `account_status_key` | `TEXT` | NO | 'account_status.active'::text | FK, DEFAULT `'account_status.active'::text` | master.lookup_value(lookup_key) | NO ACTION | — | account_status.active | Foreign key linking `account status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `identity` | `user_account` | `email_verified_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when email verified occurred. | `Personal` |
| `identity` | `user_account` | `phone_verified_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when phone verified occurred. | `Personal` |
| `identity` | `user_account` | `last_login_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when last login occurred. | `Internal` |
| `identity` | `user_account` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `identity` | `user_account` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |
| `identity` | `user_account` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |
| `identity` | `user_account` | `updated_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that last modified this record (`NULL` if system-generated). | `Personal` |
| `identity` | `user_account` | `deleted_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC soft-delete timestamp; non-null indicates logical deletion. | `Internal` |

---

## Schema `security`

Platform-wide role definitions, break-glass admin grants, immutable audit trail, and error logs.

### `security.audit_event` (BASE TABLE)

- **Security:** RLS: Enabled + Forced

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `security` | `audit_event` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `security.audit_event`. | `Internal` |
| `security` | `audit_event` | `occurred_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `security` | `audit_event` | `actor_user_id` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `actor user id` to `identity.user_account(id)`. | `Personal` |
| `security` | `audit_event` | `tenant_id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `security` | `audit_event` | `action_code` | `VARCHAR(80)` | NO | — | — | — | — | — | CSE | Stores action code for `audit event`. | `Internal` |
| `security` | `audit_event` | `resource_type` | `VARCHAR(80)` | NO | — | — | — | — | — | application | Stores resource type for `audit event`. | `Internal` |
| `security` | `audit_event` | `resource_id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Stores resource id for `audit event`. | `Internal` |
| `security` | `audit_event` | `outcome_code` | `VARCHAR(30)` | NO | 'success'::character varying | DEFAULT `'success'::character varying` | — | — | — | CSE | Stores outcome code for `audit event`. | `Internal` |
| `security` | `audit_event` | `request_id` | `VARCHAR(100)` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000101 | HTTP/backend request identifier tying database events to API logs. | `Internal` |
| `security` | `audit_event` | `source_ip` | `INET` | YES | — | — | — | — | — | [redacted synthetic value] | Stores source ip for `audit event`. | `Sensitive` |
| `security` | `audit_event` | `user_agent` | `VARCHAR(500)` | YES | — | — | — | — | — | Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/131 | Stores user agent for `audit event`. | `Personal` |
| `security` | `audit_event` | `metadata` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Structured JSONB extension payload for non-indexed attributes. | `Sensitive` |

### `security.error_event` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `security` | `error_event` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `security.error_event`. | `Internal` |
| `security` | `error_event` | `occurred_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `security` | `error_event` | `correlation_id` | `VARCHAR(100)` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000101 | Distributed request/trace correlation identifier for observability. | `Internal` |
| `security` | `error_event` | `service_name` | `VARCHAR(100)` | NO | — | — | — | — | — | talentra-api | Stores service name for `error event`. | `Internal` |
| `security` | `error_event` | `error_code` | `VARCHAR(100)` | NO | — | — | — | — | — | CSE | Stores error code for `error event`. | `Internal` |
| `security` | `error_event` | `severity_code` | `VARCHAR(20)` | NO | — | — | — | — | — | CSE | Stores severity code for `error event`. | `Internal` |
| `security` | `error_event` | `message` | `VARCHAR(1000)` | NO | — | — | — | — | — | Synthetic test event: required application field was missing. | Stores message for `error event`. | `Sensitive` |
| `security` | `error_event` | `metadata` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Structured JSONB extension payload for non-indexed attributes. | `Sensitive` |

### `security.platform_access_session` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (2):** `(expires_at > started_at)`; `((ended_at IS NULL) OR (ended_at >= started_at))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `security` | `platform_access_session` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `security.platform_access_session`. | `Internal` |
| `security` | `platform_access_session` | `user_account_id` | `UUID` | NO | — | FK | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `security` | `platform_access_session` | `reason` | `VARCHAR(500)` | NO | — | — | — | — | — | Review a reported tenant-isolation alert. | Stores reason for `platform access session`. | `Sensitive` |
| `security` | `platform_access_session` | `request_id` | `VARCHAR(100)` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000101 | HTTP/backend request identifier tying database events to API logs. | `Internal` |
| `security` | `platform_access_session` | `started_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | (expires_at > started_at); ((ended_at IS NULL) OR (ended_at >= started_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when started occurred. | `Internal` |
| `security` | `platform_access_session` | `expires_at` | `TIMESTAMPTZ` | NO | (now() + '00:30:00'::interval) | DEFAULT `(now() + '00:30:00'::interval)` | — | — | (expires_at > started_at) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when expires occurred. | `Internal` |
| `security` | `platform_access_session` | `ended_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((ended_at IS NULL) OR (ended_at >= started_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when ended occurred. | `Internal` |

### `security.platform_role_grant` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((revoked_at IS NULL) OR (revoked_at >= granted_at))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `security` | `platform_role_grant` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `security.platform_role_grant`. | `Internal` |
| `security` | `platform_role_grant` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE (user_account_id, role_definition_id) | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `security` | `platform_role_grant` | `role_definition_id` | `UUID` | NO | — | FK, UNIQUE (user_account_id, role_definition_id) | security.role_definition(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `role definition id` to `security.role_definition(id)`. | `Internal` |
| `security` | `platform_role_grant` | `granted_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | ((revoked_at IS NULL) OR (revoked_at >= granted_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when granted occurred. | `Internal` |
| `security` | `platform_role_grant` | `granted_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `granted by` to `identity.user_account(id)`. | `Personal` |
| `security` | `platform_role_grant` | `revoked_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((revoked_at IS NULL) OR (revoked_at >= granted_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when revoked occurred. | `Internal` |

### `security.role_definition` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((scope_code)::text = ANY ((ARRAY['platform'::character varying, 'tenant'::character varying, 'organisation'::character varying, 'resource'::character varying, 'self'::character varying])::text[]))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `security` | `role_definition` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `security.role_definition`. | `Internal` |
| `security` | `role_definition` | `role_code` | `VARCHAR(60)` | NO | — | UNIQUE | — | — | — | CSE | Stores role code for `role definition`. | `Internal` |
| `security` | `role_definition` | `role_name` | `VARCHAR(120)` | NO | — | — | — | — | — | Recruiter | Stores role name for `role definition`. | `Internal` |
| `security` | `role_definition` | `scope_code` | `VARCHAR(30)` | NO | — | — | — | — | ((scope_code)::text = ANY ((ARRAY['platform'::character varying, 'tenant'::character varying, 'organisation'::character varying, 'resource'::character varying, 'self'::character varying])::text[])) | CSE | Stores scope code for `role definition`. | `Internal` |
| `security` | `role_definition` | `description` | `VARCHAR(500)` | YES | — | — | — | — | — | Synthetic example for a backend hiring workflow. | Stores description for `role definition`. | `Internal` |
| `security` | `role_definition` | `is_active` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag indicating whether this record is currently active for selection. | `Internal` |

---

## Schema `tenant`

Multi-tenant workspaces (employer, university, agency, platform) and user memberships/roles.

### `tenant.tenant` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `tenant` | `tenant` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `tenant.tenant`. | `Internal` |
| `tenant` | `tenant` | `tenant_code` | `VARCHAR(60)` | NO | — | UNIQUE | — | — | — | AAROHAN-UNI | Stores tenant code for `tenant`. | `Internal` |
| `tenant` | `tenant` | `tenant_name` | `VARCHAR(180)` | NO | — | — | — | — | — | Aarohan Institute of Technology | Stores tenant name for `tenant`. | `Internal` |
| `tenant` | `tenant` | `tenant_type_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | tenant_type.university | Foreign key linking `tenant type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `tenant` | `tenant` | `tenant_status_key` | `TEXT` | NO | 'tenant_status.active'::text | FK, DEFAULT `'tenant_status.active'::text` | master.lookup_value(lookup_key) | NO ACTION | — | tenant_status.active | Foreign key linking `tenant status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `tenant` | `tenant` | `default_language` | `VARCHAR(15)` | NO | 'en'::character varying | DEFAULT `'en'::character varying` | — | — | — | en | Stores default language for `tenant`. | `Internal` |
| `tenant` | `tenant` | `default_country_code` | `CHAR(2)` | YES | — | FK | master.country(country_code) | RESTRICT | — | IN | Foreign key linking `default country code` to `master.country(country_code)`. | `Internal` |
| `tenant` | `tenant` | `branding` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores branding for `tenant`. | `Internal` |
| `tenant` | `tenant` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `tenant` | `tenant` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |
| `tenant` | `tenant` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |
| `tenant` | `tenant` | `updated_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that last modified this record (`NULL` if system-generated). | `Personal` |
| `tenant` | `tenant` | `deleted_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC soft-delete timestamp; non-null indicates logical deletion. | `Internal` |

### `tenant.tenant_membership` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((ended_at IS NULL) OR (ended_at >= joined_at))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `tenant` | `tenant_membership` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `tenant.tenant_membership`. | `Internal` |
| `tenant` | `tenant_membership` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (tenant_id, user_account_id) | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `tenant` | `tenant_membership` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE (tenant_id, user_account_id) | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `tenant` | `tenant_membership` | `membership_status_key` | `TEXT` | NO | 'membership_status.active'::text | FK, DEFAULT `'membership_status.active'::text` | master.lookup_value(lookup_key) | NO ACTION | — | membership_status.active | Foreign key linking `membership status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `tenant` | `tenant_membership` | `joined_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | ((ended_at IS NULL) OR (ended_at >= joined_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when joined occurred. | `Internal` |
| `tenant` | `tenant_membership` | `ended_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((ended_at IS NULL) OR (ended_at >= joined_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when ended occurred. | `Internal` |
| `tenant` | `tenant_membership` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `tenant` | `tenant_membership` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |
| `tenant` | `tenant_membership` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |
| `tenant` | `tenant_membership` | `updated_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that last modified this record (`NULL` if system-generated). | `Personal` |

### `tenant.tenant_role_grant` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((revoked_at IS NULL) OR (revoked_at >= granted_at))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `tenant` | `tenant_role_grant` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `tenant.tenant_role_grant`. | `Internal` |
| `tenant` | `tenant_role_grant` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (tenant_id, user_account_id, role_definition_id) | tenant.tenant(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `tenant` | `tenant_role_grant` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE (tenant_id, user_account_id, role_definition_id) | identity.user_account(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `tenant` | `tenant_role_grant` | `role_definition_id` | `UUID` | NO | — | FK, UNIQUE (tenant_id, user_account_id, role_definition_id) | security.role_definition(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `role definition id` to `security.role_definition(id)`. | `Internal` |
| `tenant` | `tenant_role_grant` | `granted_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | ((revoked_at IS NULL) OR (revoked_at >= granted_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when granted occurred. | `Internal` |
| `tenant` | `tenant_role_grant` | `granted_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `granted by` to `identity.user_account(id)`. | `Personal` |
| `tenant` | `tenant_role_grant` | `revoked_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((revoked_at IS NULL) OR (revoked_at >= granted_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when revoked occurred. | `Internal` |

---

## Schema `organisation`

Legal entities, locations, identifiers, and sub-organisation memberships within a tenant.

### `organisation.organisation` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `organisation` | `organisation` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, tenant_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `organisation.organisation`. | `Internal` |
| `organisation` | `organisation` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (id, tenant_id) | organisation.organisation(id); organisation.organisation(tenant_id); tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `organisation` | `organisation` | `parent_organisation_id` | `UUID` | YES | — | FK | organisation.organisation(id); organisation.organisation(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `parent organisation id` to `organisation.organisation(id); organisation.organisation(tenant_id)`. | `Internal` |
| `organisation` | `organisation` | `organisation_type_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | organisation_type.employer | Foreign key linking `organisation type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `organisation` | `organisation` | `legal_name` | `VARCHAR(200)` | NO | — | — | — | — | — | Nila Analytics India Private Limited | Stores legal name for `organisation`. | `Public` |
| `organisation` | `organisation` | `display_name` | `VARCHAR(180)` | NO | — | — | — | — | — | Nila Analytics | Stores display name for `organisation`. | `Public` |
| `organisation` | `organisation` | `website_url` | `VARCHAR(500)` | YES | — | — | — | — | — | https://portfolio.example.invalid | Stores website url for `organisation`. | `Internal` |
| `organisation` | `organisation` | `registration_country_code` | `CHAR(2)` | YES | — | FK | master.country(country_code) | RESTRICT | — | IN | Foreign key linking `registration country code` to `master.country(country_code)`. | `Internal` |
| `organisation` | `organisation` | `verification_status_key` | `TEXT` | NO | 'verification_status.pending'::text | FK, DEFAULT `'verification_status.pending'::text` | master.lookup_value(lookup_key) | NO ACTION | — | verification_status.verified | Foreign key linking `verification status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `organisation` | `organisation` | `is_client` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | — | true | Boolean flag controlling or indicating whether is client. | `Internal` |
| `organisation` | `organisation` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `organisation` | `organisation` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |
| `organisation` | `organisation` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |
| `organisation` | `organisation` | `updated_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that last modified this record (`NULL` if system-generated). | `Personal` |
| `organisation` | `organisation` | `deleted_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC soft-delete timestamp; non-null indicates logical deletion. | `Internal` |

### `organisation.organisation_identifier` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `organisation` | `organisation_identifier` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `organisation.organisation_identifier`. | `Internal` |
| `organisation` | `organisation_identifier` | `organisation_id` | `UUID` | NO | — | FK | organisation.organisation(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the employer, university, or agency organisation. | `Internal` |
| `organisation` | `organisation_identifier` | `country_code` | `CHAR(2)` | NO | — | FK, UNIQUE (country_code, identifier_type_code, identifier_value_token) | master.country(country_code) | RESTRICT | — | IN | ISO 3166-1 alpha-2 two-letter country code. | `Internal` |
| `organisation` | `organisation_identifier` | `identifier_type_code` | `VARCHAR(40)` | NO | — | UNIQUE (country_code, identifier_type_code, identifier_value_token) | — | — | — | CSE | Stores identifier type code for `organisation identifier`. | `Internal` |
| `organisation` | `organisation_identifier` | `identifier_value_token` | `VARCHAR(255)` | NO | — | UNIQUE (country_code, identifier_type_code, identifier_value_token) | — | — | — | [redacted synthetic value] | Stores identifier value token for `organisation identifier`. | `Sensitive` |
| `organisation` | `organisation_identifier` | `verification_status_key` | `TEXT` | NO | 'verification_status.pending'::text | FK, DEFAULT `'verification_status.pending'::text` | master.lookup_value(lookup_key) | NO ACTION | — | verification_status.pending | Foreign key linking `verification status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `organisation` | `organisation_identifier` | `verified_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when verified occurred. | `Internal` |
| `organisation` | `organisation_identifier` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `organisation` | `organisation_identifier` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `organisation.organisation_location` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `((latitude IS NULL) OR ((latitude >= ('-90'::integer)::numeric) AND (latitude <= (90)::numeric)))`; `((longitude IS NULL) OR ((longitude >= ('-180'::integer)::numeric) AND (longitude <= (180)::numeric)))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `organisation` | `organisation_location` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `organisation.organisation_location`. | `Internal` |
| `organisation` | `organisation_location` | `organisation_id` | `UUID` | NO | — | FK | organisation.organisation(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the employer, university, or agency organisation. | `Internal` |
| `organisation` | `organisation_location` | `location_name` | `VARCHAR(150)` | YES | — | — | — | — | — | Engineering Office | Stores location name for `organisation location`. | `Internal` |
| `organisation` | `organisation_location` | `address_line_1` | `VARCHAR(200)` | YES | — | — | — | — | — | Outer Ring Road, Bengaluru | Stores address line 1 for `organisation location`. | `Personal` |
| `organisation` | `organisation_location` | `address_line_2` | `VARCHAR(200)` | YES | — | — | — | — | — | Karnataka, India | Stores address line 2 for `organisation location`. | `Personal` |
| `organisation` | `organisation_location` | `city_name` | `VARCHAR(120)` | YES | — | — | — | — | — | Bengaluru | Stores city name for `organisation location`. | `Public` |
| `organisation` | `organisation_location` | `region_name` | `VARCHAR(120)` | YES | — | — | — | — | — | Karnataka | Stores region name for `organisation location`. | `Internal` |
| `organisation` | `organisation_location` | `postal_code` | `VARCHAR(30)` | YES | — | — | — | — | — | CSE | Stores postal code for `organisation location`. | `Personal` |
| `organisation` | `organisation_location` | `country_code` | `CHAR(2)` | NO | — | FK | master.country(country_code) | RESTRICT | — | IN | ISO 3166-1 alpha-2 two-letter country code. | `Internal` |
| `organisation` | `organisation_location` | `time_zone` | `VARCHAR(80)` | YES | — | — | — | — | — | Asia/Kolkata | Stores time zone for `organisation location`. | `Internal` |
| `organisation` | `organisation_location` | `latitude` | `NUMERIC(9,6)` | YES | — | — | — | — | ((latitude IS NULL) OR ((latitude >= ('-90'::integer)::numeric) AND (latitude <= (90)::numeric))) | 1 | Stores latitude for `organisation location`. | `Personal` |
| `organisation` | `organisation_location` | `longitude` | `NUMERIC(9,6)` | YES | — | — | — | — | ((longitude IS NULL) OR ((longitude >= ('-180'::integer)::numeric) AND (longitude <= (180)::numeric))) | 1 | Stores longitude for `organisation location`. | `Personal` |
| `organisation` | `organisation_location` | `is_primary` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | — | true | Boolean flag controlling or indicating whether is primary. | `Internal` |
| `organisation` | `organisation_location` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `organisation` | `organisation_location` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `organisation.organisation_membership` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `organisation` | `organisation_membership` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `organisation.organisation_membership`. | `Internal` |
| `organisation` | `organisation_membership` | `tenant_id` | `UUID` | NO | — | FK | organisation.organisation(id); organisation.organisation(tenant_id); tenant.tenant(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `organisation` | `organisation_membership` | `organisation_id` | `UUID` | NO | — | FK, UNIQUE (organisation_id, user_account_id) | organisation.organisation(id); organisation.organisation(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the employer, university, or agency organisation. | `Internal` |
| `organisation` | `organisation_membership` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE (organisation_id, user_account_id) | identity.user_account(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `organisation` | `organisation_membership` | `organisation_role_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | organisation_role.admin | Foreign key linking `organisation role key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `organisation` | `organisation_membership` | `membership_status_key` | `TEXT` | NO | 'membership_status.active'::text | FK, DEFAULT `'membership_status.active'::text` | master.lookup_value(lookup_key) | NO ACTION | — | membership_status.active | Foreign key linking `membership status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `organisation` | `organisation_membership` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `organisation` | `organisation_membership` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |
| `organisation` | `organisation_membership` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |
| `organisation` | `organisation_membership` | `updated_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that last modified this record (`NULL` if system-generated). | `Personal` |

### `organisation.verification_event` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `organisation` | `verification_event` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `organisation.verification_event`. | `Internal` |
| `organisation` | `verification_event` | `organisation_id` | `UUID` | NO | — | FK | organisation.organisation(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the employer, university, or agency organisation. | `Internal` |
| `organisation` | `verification_event` | `provider_code` | `VARCHAR(80)` | NO | — | — | — | — | — | CSE | Stores provider code for `verification event`. | `Internal` |
| `organisation` | `verification_event` | `verification_type` | `VARCHAR(80)` | NO | — | — | — | — | — | company_registration | Stores verification type for `verification event`. | `Internal` |
| `organisation` | `verification_event` | `provider_reference_token` | `VARCHAR(255)` | NO | — | — | — | — | — | [redacted synthetic value] | Stores provider reference token for `verification event`. | `Sensitive` |
| `organisation` | `verification_event` | `verification_status_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | verification_status.verified | Foreign key linking `verification status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `organisation` | `verification_event` | `checked_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when checked occurred. | `Internal` |
| `organisation` | `verification_event` | `expires_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when expires occurred. | `Internal` |
| `organisation` | `verification_event` | `metadata` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

---

## Schema `profile`

Person-owned canonical candidate profile, contacts, education, experience, skills, visibility grants, and org blocks.

### `profile.blocked_party` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `(num_nonnulls(blocked_user_account_id, blocked_organisation_id) = 1)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `blocked_party` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.blocked_party`. | `Internal` |
| `profile` | `blocked_party` | `candidate_profile_id` | `UUID` | NO | — | FK, UNIQUE (candidate_profile_id, blocked_organisation_id), UNIQUE (candidate_profile_id, blocked_user_account_id) | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `blocked_party` | `blocked_user_account_id` | `UUID` | YES | — | FK, UNIQUE (candidate_profile_id, blocked_user_account_id) | identity.user_account(id) | RESTRICT | (num_nonnulls(blocked_user_account_id, blocked_organisation_id) = 1) | 00000000-0000-4000-8000-000000000001 | Foreign key linking `blocked user account id` to `identity.user_account(id)`. | `Sensitive` |
| `profile` | `blocked_party` | `blocked_organisation_id` | `UUID` | YES | — | FK, UNIQUE (candidate_profile_id, blocked_organisation_id) | organisation.organisation(id) | RESTRICT | (num_nonnulls(blocked_user_account_id, blocked_organisation_id) = 1) | 00000000-0000-4000-8000-000000000001 | Foreign key linking `blocked organisation id` to `organisation.organisation(id)`. | `Sensitive` |
| `profile` | `blocked_party` | `block_reason_key` | `TEXT` | YES | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | block_reason.unwanted_contact | Foreign key linking `block reason key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `profile` | `blocked_party` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `profile` | `blocked_party` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |
| `profile` | `blocked_party` | `revoked_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when revoked occurred. | `Internal` |

### `profile.candidate_access_grant` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (2):** `((expires_at IS NULL) OR (expires_at > granted_at))`; `((revoked_at IS NULL) OR (revoked_at >= granted_at))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `candidate_access_grant` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.candidate_access_grant`. | `Internal` |
| `profile` | `candidate_access_grant` | `candidate_profile_id` | `UUID` | NO | — | FK, UNIQUE (candidate_profile_id, tenant_id, purpose_key) | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `candidate_access_grant` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (candidate_profile_id, tenant_id, purpose_key) | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `profile` | `candidate_access_grant` | `purpose_key` | `TEXT` | NO | — | FK, UNIQUE (candidate_profile_id, tenant_id, purpose_key) | master.lookup_value(lookup_key) | NO ACTION | — | grant_purpose.placement_support | Foreign key linking `purpose key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_access_grant` | `granted_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | ((expires_at IS NULL) OR (expires_at > granted_at)); ((revoked_at IS NULL) OR (revoked_at >= granted_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when granted occurred. | `Internal` |
| `profile` | `candidate_access_grant` | `expires_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((expires_at IS NULL) OR (expires_at > granted_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when expires occurred. | `Internal` |
| `profile` | `candidate_access_grant` | `revoked_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((revoked_at IS NULL) OR (revoked_at >= granted_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when revoked occurred. | `Internal` |
| `profile` | `candidate_access_grant` | `granted_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `granted by` to `identity.user_account(id)`. | `Personal` |

### `profile.candidate_activity_event` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `candidate_activity_event` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `profile.candidate_activity_event`. | `Internal` |
| `profile` | `candidate_activity_event` | `candidate_profile_id` | `UUID` | YES | — | FK | profile.candidate_profile(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `candidate_activity_event` | `user_account_id` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `profile` | `candidate_activity_event` | `activity_code` | `VARCHAR(80)` | NO | — | — | — | — | — | CSE | Stores activity code for `candidate activity event`. | `Internal` |
| `profile` | `candidate_activity_event` | `occurred_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `profile` | `candidate_activity_event` | `metadata` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `profile.candidate_contact` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `candidate_contact` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.candidate_contact`. | `Internal` |
| `profile` | `candidate_contact` | `candidate_profile_id` | `UUID` | NO | — | FK | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `candidate_contact` | `contact_type_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | contact_type.email | Foreign key linking `contact type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_contact` | `contact_value` | `VARCHAR(254)` | NO | — | — | — | — | — | candidate@example.invalid | Contact detail value; when the contact type is phone, policy requires E.164 format and the `+91` prefix for country `IN`. V030 adds the number-country field and phone constraint after the original ERD export. | `Personal` |
| `profile` | `candidate_contact` | `is_primary` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | — | true | Boolean flag controlling or indicating whether is primary. | `Internal` |
| `profile` | `candidate_contact` | `is_verified` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | — | true | Boolean flag controlling or indicating whether is verified. | `Internal` |
| `profile` | `candidate_contact` | `visibility_key` | `TEXT` | NO | 'visibility.private'::text | FK, DEFAULT `'visibility.private'::text` | master.lookup_value(lookup_key) | NO ACTION | — | visibility.granted | Foreign key linking `visibility key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_contact` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `profile` | `candidate_contact` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_education` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((end_month IS NULL) OR (start_month IS NULL) OR (end_month >= start_month))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `candidate_education` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.candidate_education`. | `Internal` |
| `profile` | `candidate_education` | `candidate_profile_id` | `UUID` | NO | — | FK | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `candidate_education` | `institution_name` | `VARCHAR(200)` | NO | — | — | — | — | — | Aarohan Institute of Technology | Stores institution name for `candidate education`. | `Internal` |
| `profile` | `candidate_education` | `qualification_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | qualification.bachelors | Foreign key linking `qualification key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_education` | `field_of_study` | `VARCHAR(150)` | YES | — | — | — | — | — | Computer Science and Engineering | Stores field of study for `candidate education`. | `Internal` |
| `profile` | `candidate_education` | `start_month` | `DATE` | YES | — | — | — | — | ((end_month IS NULL) OR (start_month IS NULL) OR (end_month >= start_month)) | 2026-06-15 | Stores start month for `candidate education`. | `Internal` |
| `profile` | `candidate_education` | `end_month` | `DATE` | YES | — | — | — | — | ((end_month IS NULL) OR (start_month IS NULL) OR (end_month >= start_month)) | 2026-06-15 | Stores end month for `candidate education`. | `Internal` |
| `profile` | `candidate_education` | `grade_value` | `VARCHAR(40)` | YES | — | — | — | — | — | 8.2 | Stores grade value for `candidate education`. | `Internal` |
| `profile` | `candidate_education` | `grade_scale` | `VARCHAR(40)` | YES | — | — | — | — | — | 10-point CGPA | Stores grade scale for `candidate education`. | `Internal` |
| `profile` | `candidate_education` | `country_code` | `CHAR(2)` | YES | — | FK | master.country(country_code) | RESTRICT | — | IN | ISO 3166-1 alpha-2 two-letter country code. | `Internal` |
| `profile` | `candidate_education` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `profile` | `candidate_education` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_experience` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (2):** `((end_month IS NULL) OR (start_month IS NULL) OR (end_month >= start_month))`; `((NOT is_current) OR (end_month IS NULL))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `candidate_experience` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.candidate_experience`. | `Internal` |
| `profile` | `candidate_experience` | `candidate_profile_id` | `UUID` | NO | — | FK | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `candidate_experience` | `organisation_name` | `VARCHAR(200)` | NO | — | — | — | — | — | Nila Analytics India Private Limited | Stores organisation name for `candidate experience`. | `Internal` |
| `profile` | `candidate_experience` | `job_title` | `VARCHAR(150)` | NO | — | — | — | — | — | Software Engineering Intern | Stores job title for `candidate experience`. | `Internal` |
| `profile` | `candidate_experience` | `employment_type_key` | `TEXT` | YES | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | employment_type.permanent | Foreign key linking `employment type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_experience` | `start_month` | `DATE` | YES | — | — | — | — | ((end_month IS NULL) OR (start_month IS NULL) OR (end_month >= start_month)) | 2026-06-15 | Stores start month for `candidate experience`. | `Internal` |
| `profile` | `candidate_experience` | `end_month` | `DATE` | YES | — | — | — | — | ((end_month IS NULL) OR (start_month IS NULL) OR (end_month >= start_month)); ((NOT is_current) OR (end_month IS NULL)) | 2026-06-15 | Stores end month for `candidate experience`. | `Internal` |
| `profile` | `candidate_experience` | `is_current` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | ((NOT is_current) OR (end_month IS NULL)) | true | Boolean flag controlling or indicating whether is current. | `Internal` |
| `profile` | `candidate_experience` | `description` | `TEXT` | YES | — | — | — | — | — | Built and tested an internal hiring workflow API. | Stores description for `candidate experience`. | `Internal` |
| `profile` | `candidate_experience` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `profile` | `candidate_experience` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_language` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `candidate_language` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.candidate_language`. | `Internal` |
| `profile` | `candidate_language` | `candidate_profile_id` | `UUID` | NO | — | FK, UNIQUE (candidate_profile_id, language_code) | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `candidate_language` | `language_code` | `VARCHAR(15)` | NO | — | UNIQUE (candidate_profile_id, language_code) | — | — | — | en | Stores language code for `candidate language`. | `Internal` |
| `profile` | `candidate_language` | `proficiency_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | proficiency.advanced | Foreign key linking `proficiency key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_language` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `profile` | `candidate_language` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_profile` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `(total_experience_months >= 0)`; `((profile_completion_score >= (0)::numeric) AND (profile_completion_score <= (100)::numeric))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `candidate_profile` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.candidate_profile`. | `Internal` |
| `profile` | `candidate_profile` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `profile` | `candidate_profile` | `full_name` | `VARCHAR(150)` | NO | — | — | — | — | — | Aarav Narayan (synthetic) | Stores full name for `candidate profile`. | `Personal` |
| `profile` | `candidate_profile` | `headline` | `VARCHAR(200)` | YES | — | — | — | — | — | Graduate Software Engineer \| Python \| SQL | Stores headline for `candidate profile`. | `Personal` |
| `profile` | `candidate_profile` | `summary` | `TEXT` | YES | — | — | — | — | — | Final-year computer science student seeking a backend engineering role. | Stores summary for `candidate profile`. | `Personal` |
| `profile` | `candidate_profile` | `date_of_birth` | `DATE` | YES | — | — | — | — | — | 2003-04-12 | Stores date of birth for `candidate profile`. | `Personal` |
| `profile` | `candidate_profile` | `current_country_code` | `CHAR(2)` | YES | — | FK | master.country(country_code) | RESTRICT | — | IN | Foreign key linking `current country code` to `master.country(country_code)`. | `Internal` |
| `profile` | `candidate_profile` | `current_city_name` | `VARCHAR(120)` | YES | — | — | — | — | — | Bengaluru | Stores current city name for `candidate profile`. | `Personal` |
| `profile` | `candidate_profile` | `total_experience_months` | `INTEGER` | NO | 0 | DEFAULT `0` | — | — | (total_experience_months >= 0) | 0 | Stores total experience months for `candidate profile`. | `Internal` |
| `profile` | `candidate_profile` | `profile_visibility_key` | `TEXT` | NO | 'profile_visibility.private'::text | FK, DEFAULT `'profile_visibility.private'::text` | master.lookup_value(lookup_key) | NO ACTION | — | profile_visibility.discoverable | Foreign key linking `profile visibility key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_profile` | `profile_completion_score` | `NUMERIC(5,2)` | NO | 0 | DEFAULT `0` | — | — | ((profile_completion_score >= (0)::numeric) AND (profile_completion_score <= (100)::numeric)) | 72.50 | Stores profile completion score for `candidate profile`. | `Internal` |
| `profile` | `candidate_profile` | `preferred_language` | `VARCHAR(15)` | NO | 'en'::character varying | DEFAULT `'en'::character varying` | — | — | — | en | Stores preferred language for `candidate profile`. | `Internal` |
| `profile` | `candidate_profile` | `profile_status_key` | `TEXT` | NO | 'profile_status.active'::text | FK, DEFAULT `'profile_status.active'::text` | master.lookup_value(lookup_key) | NO ACTION | — | profile_status.active | Foreign key linking `profile status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_profile` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `profile` | `candidate_profile` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |
| `profile` | `candidate_profile` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |
| `profile` | `candidate_profile` | `updated_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that last modified this record (`NULL` if system-generated). | `Personal` |
| `profile` | `candidate_profile` | `deleted_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC soft-delete timestamp; non-null indicates logical deletion. | `Internal` |

### `profile.candidate_project` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((end_date IS NULL) OR (start_date IS NULL) OR (end_date >= start_date))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `candidate_project` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.candidate_project`. | `Internal` |
| `profile` | `candidate_project` | `candidate_profile_id` | `UUID` | NO | — | FK | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `candidate_project` | `project_name` | `VARCHAR(180)` | NO | — | — | — | — | — | Hiring Funnel API | Stores project name for `candidate project`. | `Internal` |
| `profile` | `candidate_project` | `role_name` | `VARCHAR(150)` | YES | — | — | — | — | — | Backend developer | Stores role name for `candidate project`. | `Internal` |
| `profile` | `candidate_project` | `description` | `TEXT` | YES | — | — | — | — | — | Synthetic example for a backend hiring workflow. | Stores description for `candidate project`. | `Internal` |
| `profile` | `candidate_project` | `start_date` | `DATE` | YES | — | — | — | — | ((end_date IS NULL) OR (start_date IS NULL) OR (end_date >= start_date)) | 2026-06-15 | Stores start date for `candidate project`. | `Internal` |
| `profile` | `candidate_project` | `end_date` | `DATE` | YES | — | — | — | — | ((end_date IS NULL) OR (start_date IS NULL) OR (end_date >= start_date)) | 2026-06-15 | Stores end date for `candidate project`. | `Internal` |
| `profile` | `candidate_project` | `project_url` | `VARCHAR(500)` | YES | — | — | — | — | — | https://code.example.invalid/hiring-funnel | Stores project url for `candidate project`. | `Internal` |
| `profile` | `candidate_project` | `outcome` | `VARCHAR(500)` | YES | — | — | — | — | — | Reduced duplicate application submissions with an idempotent API endpoint. | Stores outcome for `candidate project`. | `Internal` |
| `profile` | `candidate_project` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `profile` | `candidate_project` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_skill` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((years_experience IS NULL) OR (years_experience >= (0)::numeric))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `candidate_skill` | `candidate_profile_id` | `UUID` | NO | — | PK, FK | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `candidate_skill` | `skill_id` | `UUID` | NO | — | FK | master.skill(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `skill id` to `master.skill(id)`. | `Internal` |
| `profile` | `candidate_skill` | `proficiency_key` | `TEXT` | NO | 'proficiency.working'::text | FK, DEFAULT `'proficiency.working'::text` | master.lookup_value(lookup_key) | NO ACTION | — | proficiency.working | Foreign key linking `proficiency key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_skill` | `years_experience` | `NUMERIC(4,1)` | YES | — | — | — | — | ((years_experience IS NULL) OR (years_experience >= (0)::numeric)) | 1.5 | Stores years experience for `candidate skill`. | `Internal` |
| `profile` | `candidate_skill` | `is_primary` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | — | true | Boolean flag controlling or indicating whether is primary. | `Internal` |
| `profile` | `candidate_skill` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `profile` | `candidate_skill` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.candidate_tenant_affiliation` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((end_date IS NULL) OR (start_date IS NULL) OR (end_date >= start_date))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `candidate_tenant_affiliation` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.candidate_tenant_affiliation`. | `Internal` |
| `profile` | `candidate_tenant_affiliation` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (tenant_id, candidate_profile_id, affiliation_type_key) | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `profile` | `candidate_tenant_affiliation` | `candidate_profile_id` | `UUID` | NO | — | FK, UNIQUE (tenant_id, candidate_profile_id, affiliation_type_key) | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `candidate_tenant_affiliation` | `affiliation_type_key` | `TEXT` | NO | — | FK, UNIQUE (tenant_id, candidate_profile_id, affiliation_type_key) | master.lookup_value(lookup_key) | NO ACTION | — | affiliation_type.student | Foreign key linking `affiliation type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_tenant_affiliation` | `external_student_or_member_ref` | `VARCHAR(120)` | YES | — | — | — | — | — | AAROHAN-CSE-2026-001 | Stores external student or member ref for `candidate tenant affiliation`. | `Internal` |
| `profile` | `candidate_tenant_affiliation` | `start_date` | `DATE` | YES | — | — | — | — | ((end_date IS NULL) OR (start_date IS NULL) OR (end_date >= start_date)) | 2026-06-15 | Stores start date for `candidate tenant affiliation`. | `Internal` |
| `profile` | `candidate_tenant_affiliation` | `end_date` | `DATE` | YES | — | — | — | — | ((end_date IS NULL) OR (start_date IS NULL) OR (end_date >= start_date)) | 2026-06-15 | Stores end date for `candidate tenant affiliation`. | `Internal` |
| `profile` | `candidate_tenant_affiliation` | `affiliation_status_key` | `TEXT` | NO | 'affiliation_status.active'::text | FK, DEFAULT `'affiliation_status.active'::text` | master.lookup_value(lookup_key) | NO ACTION | — | affiliation_status.active | Foreign key linking `affiliation status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `candidate_tenant_affiliation` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `profile` | `candidate_tenant_affiliation` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.job_search_event` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(result_count >= 0)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `job_search_event` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `profile.job_search_event`. | `Internal` |
| `profile` | `job_search_event` | `candidate_profile_id` | `UUID` | YES | — | FK | profile.candidate_profile(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `job_search_event` | `query_text` | `VARCHAR(500)` | YES | — | — | — | — | — | graduate software engineer Bengaluru | Stores query text for `job search event`. | `Internal` |
| `profile` | `job_search_event` | `filters` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores filters for `job search event`. | `Internal` |
| `profile` | `job_search_event` | `result_count` | `INTEGER` | NO | 0 | DEFAULT `0` | — | — | (result_count >= 0) | 1 | Aggregate counter tracking the number of result. | `Internal` |
| `profile` | `job_search_event` | `searched_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when searched occurred. | `Internal` |
| `profile` | `job_search_event` | `session_id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Stores session id for `job search event`. | `Internal` |

### `profile.resume_document` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (2):** `(version_number > 0)`; `(file_size_bytes > 0)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `resume_document` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.resume_document`. | `Internal` |
| `profile` | `resume_document` | `candidate_profile_id` | `UUID` | NO | — | FK, UNIQUE (candidate_profile_id, version_number), UNIQUE | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `resume_document` | `version_number` | `INTEGER` | NO | — | UNIQUE (candidate_profile_id, version_number) | — | — | (version_number > 0) | 1 | Stores version number for `resume document`. | `Internal` |
| `profile` | `resume_document` | `object_storage_key` | `VARCHAR(500)` | NO | — | — | — | — | — | resumes/synthetic-candidate-0001/cv-v1.pdf | Controlled vocabulary key from `master.lookup_value` representing object storage. | `Internal` |
| `profile` | `resume_document` | `file_name` | `VARCHAR(255)` | NO | — | — | — | — | — | aarav_narayan_resume.pdf | Stores file name for `resume document`. | `Internal` |
| `profile` | `resume_document` | `mime_type` | `VARCHAR(120)` | NO | — | — | — | — | — | application/pdf | Stores mime type for `resume document`. | `Internal` |
| `profile` | `resume_document` | `file_size_bytes` | `BIGINT` | NO | — | — | — | — | (file_size_bytes > 0) | 1 | Stores file size bytes for `resume document`. | `Internal` |
| `profile` | `resume_document` | `sha256_checksum` | `CHAR(64)` | NO | — | — | — | — | — | 029db69042fc7c44ff579b8287b28f42b90112f3338ca818021d2bfd4abbe106 | Stores sha256 checksum for `resume document`. | `Internal` |
| `profile` | `resume_document` | `document_status_key` | `TEXT` | NO | 'document_status.quarantined'::text | FK, DEFAULT `'document_status.quarantined'::text` | master.lookup_value(lookup_key) | NO ACTION | — | document_status.quarantined | Foreign key linking `document status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `profile` | `resume_document` | `language_code` | `VARCHAR(15)` | YES | — | — | — | — | — | en | Stores language code for `resume document`. | `Internal` |
| `profile` | `resume_document` | `is_current` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | — | true | Boolean flag controlling or indicating whether is current. | `Internal` |
| `profile` | `resume_document` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `profile` | `resume_document` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `profile.resume_template` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `resume_template` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.resume_template`. | `Internal` |
| `profile` | `resume_template` | `template_code` | `VARCHAR(80)` | NO | — | UNIQUE | — | — | — | CSE | Stores template code for `resume template`. | `Internal` |
| `profile` | `resume_template` | `template_name` | `VARCHAR(160)` | NO | — | — | — | — | — | Graduate Engineer CV | Stores template name for `resume template`. | `Internal` |
| `profile` | `resume_template` | `description` | `VARCHAR(500)` | YES | — | — | — | — | — | Synthetic example for a backend hiring workflow. | Stores description for `resume template`. | `Internal` |
| `profile` | `resume_template` | `is_active` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag indicating whether this record is currently active for selection. | `Internal` |
| `profile` | `resume_template` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |

### `profile.resume_template_translation` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `resume_template_translation` | `resume_template_id` | `UUID` | NO | — | PK, FK | profile.resume_template(id) | CASCADE | — | 00000000-0000-4000-8000-000000000001 | Primary key identifying a row in `profile.resume_template_translation`. | `Personal` |
| `profile` | `resume_template_translation` | `language_code` | `VARCHAR(15)` | NO | — | — | — | — | — | en | Stores language code for `resume template translation`. | `Internal` |
| `profile` | `resume_template_translation` | `display_name` | `VARCHAR(160)` | NO | — | — | — | — | — | Aarav Narayan (synthetic) | Stores display name for `resume template translation`. | `Personal` |
| `profile` | `resume_template_translation` | `help_text` | `VARCHAR(1000)` | YES | — | — | — | — | — | Add recent education, project work, and relevant technical skills. | Stores help text for `resume template translation`. | `Internal` |

### `profile.self_assessment` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (4):** `((completed_at IS NULL) OR (completed_at >= started_at))`; `((score IS NULL) OR (score >= (0)::numeric))`; `((maximum_score IS NULL) OR (maximum_score > (0)::numeric))`; `((score IS NULL) OR (maximum_score IS NULL) OR (score <= maximum_score))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `self_assessment` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.self_assessment`. | `Internal` |
| `profile` | `self_assessment` | `candidate_profile_id` | `UUID` | NO | — | FK | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `profile` | `self_assessment` | `assessment_code` | `VARCHAR(80)` | NO | — | — | — | — | — | CSE | Stores assessment code for `self assessment`. | `Internal` |
| `profile` | `self_assessment` | `title` | `VARCHAR(180)` | NO | — | — | — | — | — | Graduate Software Engineer | Stores title for `self assessment`. | `Internal` |
| `profile` | `self_assessment` | `started_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | ((completed_at IS NULL) OR (completed_at >= started_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when started occurred. | `Internal` |
| `profile` | `self_assessment` | `completed_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((completed_at IS NULL) OR (completed_at >= started_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when completed occurred. | `Internal` |
| `profile` | `self_assessment` | `score` | `NUMERIC(7,2)` | YES | — | — | — | — | ((score IS NULL) OR (score >= (0)::numeric)); ((score IS NULL) OR (maximum_score IS NULL) OR (score <= maximum_score)) | 1 | Stores score for `self assessment`. | `Internal` |
| `profile` | `self_assessment` | `maximum_score` | `NUMERIC(7,2)` | YES | — | — | — | — | ((maximum_score IS NULL) OR (maximum_score > (0)::numeric)); ((score IS NULL) OR (maximum_score IS NULL) OR (score <= maximum_score)) | 750000.00 | Stores maximum score for `self assessment`. | `Internal` |
| `profile` | `self_assessment` | `result_payload` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores result payload for `self assessment`. | `Internal` |

### `profile.self_assessment_response` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `self_assessment_response` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `profile.self_assessment_response`. | `Internal` |
| `profile` | `self_assessment_response` | `self_assessment_id` | `UUID` | NO | — | FK, UNIQUE (self_assessment_id, question_key) | profile.self_assessment(id) | CASCADE | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `self assessment id` to `profile.self_assessment(id)`. | `Internal` |
| `profile` | `self_assessment_response` | `question_key` | `VARCHAR(100)` | NO | — | UNIQUE (self_assessment_id, question_key) | — | — | — | backend_project_experience | Controlled vocabulary key from `master.lookup_value` representing question. | `Internal` |
| `profile` | `self_assessment_response` | `response_payload` | `JSONB` | NO | — | — | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores response payload for `self assessment response`. | `Internal` |
| `profile` | `self_assessment_response` | `score` | `NUMERIC(7,2)` | YES | — | — | — | — | — | 1 | Stores score for `self assessment response`. | `Internal` |
| `profile` | `self_assessment_response` | `answered_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when answered occurred. | `Internal` |

### `profile.v_candidate_discovery` (VIEW)

- **Security:** VIEW (inherits underlying RLS)

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `profile` | `v_candidate_discovery` | `id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Stores id for `v candidate discovery`. | `Internal` |
| `profile` | `v_candidate_discovery` | `full_name` | `VARCHAR(150)` | YES | — | — | — | — | — | Aarav Narayan (synthetic) | Stores full name for `v candidate discovery`. | `Personal` |
| `profile` | `v_candidate_discovery` | `headline` | `VARCHAR(200)` | YES | — | — | — | — | — | Graduate Software Engineer \| Python \| SQL | Stores headline for `v candidate discovery`. | `Personal` |
| `profile` | `v_candidate_discovery` | `summary` | `TEXT` | YES | — | — | — | — | — | Synthetic example for a backend hiring workflow. | Stores summary for `v candidate discovery`. | `Personal` |
| `profile` | `v_candidate_discovery` | `current_country_code` | `CHAR(2)` | YES | — | — | — | — | — | IN | Stores current country code for `v candidate discovery`. | `Internal` |
| `profile` | `v_candidate_discovery` | `current_city_name` | `VARCHAR(120)` | YES | — | — | — | — | — | Bengaluru | Stores current city name for `v candidate discovery`. | `Personal` |
| `profile` | `v_candidate_discovery` | `total_experience_months` | `INTEGER` | YES | — | — | — | — | — | 1 | Stores total experience months for `v candidate discovery`. | `Internal` |
| `profile` | `v_candidate_discovery` | `profile_visibility_key` | `TEXT` | YES | — | — | — | — | — | profile_visibility.discoverable | Controlled vocabulary key from `master.lookup_value` representing profile visibility. | `Internal` |
| `profile` | `v_candidate_discovery` | `profile_completion_score` | `NUMERIC(5,2)` | YES | — | — | — | — | — | 1 | Stores profile completion score for `v candidate discovery`. | `Internal` |
| `profile` | `v_candidate_discovery` | `preferred_language` | `VARCHAR(15)` | YES | — | — | — | — | — | en | Stores preferred language for `v candidate discovery`. | `Internal` |
| `profile` | `v_candidate_discovery` | `updated_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |

---

## Schema `recruitment`

Tenant-owned job requisitions, screening questionnaires, canonical applications, recruiter team assignments, and university visibility grants.

### `recruitment.application` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `(attempt_number > 0)`; `(row_version > 0)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `application` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `recruitment.application`. | `Internal` |
| `recruitment` | `application` | `tenant_id` | `UUID` | NO | — | FK | recruitment.job_requirement(id); recruitment.job_requirement(tenant_id); tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `recruitment` | `application` | `job_requirement_id` | `UUID` | NO | — | FK, UNIQUE (job_requirement_id, candidate_profile_id, attempt_number), UNIQUE (job_requirement_id, candidate_profile_id) | recruitment.job_requirement(id); recruitment.job_requirement(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `recruitment` | `application` | `candidate_profile_id` | `UUID` | NO | — | FK, UNIQUE (job_requirement_id, candidate_profile_id, attempt_number), UNIQUE (job_requirement_id, candidate_profile_id) | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `recruitment` | `application` | `attempt_number` | `SMALLINT` | NO | 1 | UNIQUE (job_requirement_id, candidate_profile_id, attempt_number), DEFAULT `1` | — | — | (attempt_number > 0) | 1 | Stores attempt number for `application`. | `Internal` |
| `recruitment` | `application` | `application_status_key` | `TEXT` | NO | 'application_status.applied'::text | FK, DEFAULT `'application_status.applied'::text` | master.lookup_value(lookup_key) | NO ACTION | — | application_status.applied | Foreign key linking `application status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `application` | `application_source_key` | `TEXT` | NO | 'application_source.direct'::text | FK, DEFAULT `'application_source.direct'::text` | master.lookup_value(lookup_key) | NO ACTION | — | application_source.campus | Foreign key linking `application source key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `application` | `cover_note` | `TEXT` | YES | — | — | — | — | — | I am interested in backend engineering and have built projects with Python and PostgreSQL. | Stores cover note for `application`. | `Internal` |
| `recruitment` | `application` | `submitted_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when submitted occurred. | `Internal` |
| `recruitment` | `application` | `withdrawn_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when withdrawn occurred. | `Internal` |
| `recruitment` | `application` | `row_version` | `INTEGER` | NO | 1 | DEFAULT `1` | — | — | (row_version > 0) | 1 | Optimistic concurrency control counter incremented on updates to prevent lost writes. | `Internal` |
| `recruitment` | `application` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `recruitment` | `application` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |
| `recruitment` | `application` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |
| `recruitment` | `application` | `updated_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | User account that last modified this record (`NULL` if system-generated). | `Personal` |

### `recruitment.application_answer` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `application_answer` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, question_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `recruitment.application_answer`. | `Internal` |
| `recruitment` | `application_answer` | `application_id` | `UUID` | NO | — | FK, UNIQUE (application_id, question_id) | recruitment.application(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the canonical job application in `recruitment.application`. | `Internal` |
| `recruitment` | `application_answer` | `question_id` | `UUID` | NO | — | FK, UNIQUE (application_id, question_id), UNIQUE (id, question_id) | recruitment.questionnaire_question(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `question id` to `recruitment.questionnaire_question(id)`. | `Internal` |
| `recruitment` | `application_answer` | `answer_text` | `TEXT` | YES | — | — | — | — | — | I built a course project using Python, PostgreSQL, and automated tests. | Stores answer text for `application answer`. | `Internal` |
| `recruitment` | `application_answer` | `answered_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when answered occurred. | `Internal` |

### `recruitment.application_answer_option` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `application_answer_option` | `application_answer_id` | `UUID` | NO | — | PK, FK | recruitment.application_answer(id); recruitment.application_answer(question_id) | CASCADE | — | 00000000-0000-4000-8000-000000000001 | Primary key identifying a row in `recruitment.application_answer_option`. | `Internal` |
| `recruitment` | `application_answer_option` | `question_option_id` | `UUID` | NO | — | FK | recruitment.question_option(id); recruitment.question_option(question_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `question option id` to `recruitment.question_option(id); recruitment.question_option(question_id)`. | `Internal` |
| `recruitment` | `application_answer_option` | `question_id` | `UUID` | NO | — | FK | recruitment.application_answer(id); recruitment.application_answer(question_id); recruitment.question_option(id); recruitment.question_option(question_id) | CASCADE; RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `question id` to `recruitment.application_answer(id); recruitment.application_answer(question_id); recruitment.question_option(id); recruitment.question_option(question_id)`. | `Internal` |

### `recruitment.application_status_event` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `application_status_event` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `recruitment.application_status_event`. | `Internal` |
| `recruitment` | `application_status_event` | `application_id` | `UUID` | NO | — | FK | recruitment.application(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the canonical job application in `recruitment.application`. | `Internal` |
| `recruitment` | `application_status_event` | `previous_status_key` | `TEXT` | YES | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | application_status.applied | Foreign key linking `previous status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `application_status_event` | `new_status_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | application_status.screening | Foreign key linking `new status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `application_status_event` | `changed_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when changed occurred. | `Internal` |
| `recruitment` | `application_status_event` | `changed_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `changed by` to `identity.user_account(id)`. | `Internal` |
| `recruitment` | `application_status_event` | `note` | `VARCHAR(1000)` | YES | — | — | — | — | — | Initial application review completed. | Stores note for `application status event`. | `Internal` |
| `recruitment` | `application_status_event` | `metadata` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `recruitment.application_visibility_grant` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `((expires_at IS NULL) OR (expires_at > granted_at))`; `((revoked_at IS NULL) OR (revoked_at >= granted_at))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `application_visibility_grant` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `recruitment.application_visibility_grant`. | `Internal` |
| `recruitment` | `application_visibility_grant` | `application_id` | `UUID` | NO | — | FK, UNIQUE (application_id, tenant_id, purpose_key) | recruitment.application(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the canonical job application in `recruitment.application`. | `Internal` |
| `recruitment` | `application_visibility_grant` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (application_id, tenant_id, purpose_key) | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `recruitment` | `application_visibility_grant` | `purpose_key` | `TEXT` | NO | — | FK, UNIQUE (application_id, tenant_id, purpose_key) | master.lookup_value(lookup_key) | NO ACTION | — | grant_purpose.placement_support | Foreign key linking `purpose key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `application_visibility_grant` | `granted_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | ((expires_at IS NULL) OR (expires_at > granted_at)); ((revoked_at IS NULL) OR (revoked_at >= granted_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when granted occurred. | `Internal` |
| `recruitment` | `application_visibility_grant` | `expires_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((expires_at IS NULL) OR (expires_at > granted_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when expires occurred. | `Internal` |
| `recruitment` | `application_visibility_grant` | `revoked_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((revoked_at IS NULL) OR (revoked_at >= granted_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when revoked occurred. | `Internal` |
| `recruitment` | `application_visibility_grant` | `granted_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `granted by` to `identity.user_account(id)`. | `Personal` |

### `recruitment.candidate_referral` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((referral_status)::text = ANY ((ARRAY['submitted'::character varying, 'reviewing'::character varying, 'accepted'::character varying, 'rejected'::character varying, 'expired'::character varying])::text[]))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `candidate_referral` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `recruitment.candidate_referral`. | `Internal` |
| `recruitment` | `candidate_referral` | `referrer_user_id` | `UUID` | NO | — | FK | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `referrer user id` to `identity.user_account(id)`. | `Internal` |
| `recruitment` | `candidate_referral` | `referred_candidate_profile_id` | `UUID` | NO | — | FK | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `referred candidate profile id` to `profile.candidate_profile(id)`. | `Personal` |
| `recruitment` | `candidate_referral` | `job_requirement_id` | `UUID` | YES | — | FK | recruitment.job_requirement(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `recruitment` | `candidate_referral` | `referral_code` | `VARCHAR(80)` | NO | — | UNIQUE | — | — | — | CSE | Stores referral code for `candidate referral`. | `Internal` |
| `recruitment` | `candidate_referral` | `referral_status` | `VARCHAR(40)` | NO | 'submitted'::character varying | DEFAULT `'submitted'::character varying` | — | — | ((referral_status)::text = ANY ((ARRAY['submitted'::character varying, 'reviewing'::character varying, 'accepted'::character varying, 'rejected'::character varying, 'expired'::character varying])::text[])) | pending | Stores referral status for `candidate referral`. | `Internal` |
| `recruitment` | `candidate_referral` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `recruitment` | `candidate_referral` | `accepted_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when accepted occurred. | `Internal` |

### `recruitment.job_questionnaire` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `job_questionnaire` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (job_requirement_id, id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `recruitment.job_questionnaire`. | `Internal` |
| `recruitment` | `job_questionnaire` | `job_requirement_id` | `UUID` | NO | — | FK, UNIQUE (job_requirement_id, id) | recruitment.job_requirement(id) | CASCADE | — | 00000000-0000-4000-8000-000000000001 | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `recruitment` | `job_questionnaire` | `title` | `VARCHAR(180)` | NO | — | — | — | — | — | Graduate Software Engineer | Stores title for `job questionnaire`. | `Internal` |
| `recruitment` | `job_questionnaire` | `is_required` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | — | true | Boolean flag controlling or indicating whether is required. | `Internal` |
| `recruitment` | `job_questionnaire` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |

### `recruitment.job_requirement` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (10):** `(positions_available > 0)`; `((minimum_experience_months IS NULL) OR (minimum_experience_months >= 0))`; `((maximum_experience_months IS NULL) OR (maximum_experience_months >= 0))`; `(row_version > 0)` ...

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `job_requirement` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, tenant_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `recruitment.job_requirement`. | `Internal` |
| `recruitment` | `job_requirement` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (id, tenant_id) | organisation.organisation(id); organisation.organisation(tenant_id); tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `recruitment` | `job_requirement` | `organisation_id` | `UUID` | NO | — | FK | organisation.organisation(id); organisation.organisation(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the employer, university, or agency organisation. | `Internal` |
| `recruitment` | `job_requirement` | `public_id` | `VARCHAR(40)` | NO | — | UNIQUE | — | — | — | TAL-IN-BLR-2026-001 | Stores public id for `job requirement`. | `Internal` |
| `recruitment` | `job_requirement` | `title` | `VARCHAR(200)` | NO | — | — | — | — | — | Graduate Software Engineer | Stores title for `job requirement`. | `Public` |
| `recruitment` | `job_requirement` | `description` | `TEXT` | NO | — | — | — | — | — | Develop and test backend APIs for a hiring platform; collaborate with product and data teams. | Stores description for `job requirement`. | `Public` |
| `recruitment` | `job_requirement` | `job_category_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | job_category.permanent | Foreign key linking `job category key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `job_requirement` | `employment_type_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | employment_type.permanent | Foreign key linking `employment type key` to `master.lookup_value(lookup_key)`. | `Public` |
| `recruitment` | `job_requirement` | `work_arrangement_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | work_arrangement.hybrid | Foreign key linking `work arrangement key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `job_requirement` | `job_status_key` | `TEXT` | NO | 'job_status.draft'::text | FK, DEFAULT `'job_status.draft'::text` | master.lookup_value(lookup_key) | NO ACTION | — | job_status.published | Foreign key linking `job status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `job_requirement` | `seniority_key` | `TEXT` | YES | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | seniority.entry | Foreign key linking `seniority key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `job_requirement` | `country_code` | `CHAR(2)` | YES | — | FK | master.country(country_code) | NO ACTION | — | IN | ISO 3166-1 alpha-2 two-letter country code. | `Internal` |
| `recruitment` | `job_requirement` | `city_name` | `VARCHAR(120)` | YES | — | — | — | — | — | Bengaluru | Stores city name for `job requirement`. | `Personal` |
| `recruitment` | `job_requirement` | `positions_available` | `INTEGER` | NO | 1 | DEFAULT `1` | — | — | (positions_available > 0) | 2 | Stores positions available for `job requirement`. | `Internal` |
| `recruitment` | `job_requirement` | `minimum_experience_months` | `INTEGER` | YES | — | — | — | — | ((minimum_experience_months IS NULL) OR (minimum_experience_months >= 0)); ((maximum_experience_months IS NULL) OR (minimum_experience_months IS NULL) OR (maximum_experience_months >= minimum_experience_months)) | 0 | Stores minimum experience months for `job requirement`. | `Internal` |
| `recruitment` | `job_requirement` | `maximum_experience_months` | `INTEGER` | YES | — | — | — | — | ((maximum_experience_months IS NULL) OR (maximum_experience_months >= 0)); ((maximum_experience_months IS NULL) OR (minimum_experience_months IS NULL) OR (maximum_experience_months >= minimum_experience_months)) | 24 | Stores maximum experience months for `job requirement`. | `Internal` |
| `recruitment` | `job_requirement` | `salary_min` | `NUMERIC(14,2)` | YES | — | — | — | — | ((salary_min IS NULL) OR (salary_min >= (0)::numeric)); ((salary_max IS NULL) OR (salary_min IS NULL) OR (salary_max >= salary_min)); (((salary_min IS NULL) AND (salary_max IS NULL) AND (salary_currency_code IS NULL)) OR (salary_currency_code IS NOT NULL)) | 600000.00 | Minimum offered compensation amount for the role. | `Sensitive` |
| `recruitment` | `job_requirement` | `salary_max` | `NUMERIC(14,2)` | YES | — | — | — | — | ((salary_max IS NULL) OR (salary_max >= (0)::numeric)); ((salary_max IS NULL) OR (salary_min IS NULL) OR (salary_max >= salary_min)); (((salary_min IS NULL) AND (salary_max IS NULL) AND (salary_currency_code IS NULL)) OR (salary_currency_code IS NOT NULL)) | 900000.00 | Maximum offered compensation amount for the role. | `Sensitive` |
| `recruitment` | `job_requirement` | `salary_currency_code` | `CHAR(3)` | YES | — | FK | master.currency(currency_code) | NO ACTION | (((salary_min IS NULL) AND (salary_max IS NULL) AND (salary_currency_code IS NULL)) OR (salary_currency_code IS NOT NULL)) | INR | Foreign key linking `salary currency code` to `master.currency(currency_code)`. | `Sensitive` |
| `recruitment` | `job_requirement` | `salary_period_key` | `TEXT` | YES | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | salary_period.year | Foreign key linking `salary period key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `recruitment` | `job_requirement` | `open_to_consultants` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | — | true | Stores open to consultants for `job requirement`. | `Internal` |
| `recruitment` | `job_requirement` | `published_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((application_deadline IS NULL) OR (published_at IS NULL) OR (application_deadline >= published_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when published occurred. | `Public` |
| `recruitment` | `job_requirement` | `application_deadline` | `TIMESTAMPTZ` | YES | — | — | — | — | ((application_deadline IS NULL) OR (published_at IS NULL) OR (application_deadline >= published_at)) | 2026-06-15 09:00:00+05:30 | Stores application deadline for `job requirement`. | `Internal` |
| `recruitment` | `job_requirement` | `source_system` | `VARCHAR(80)` | YES | — | UNIQUE (source_system, source_record_id) | — | — | — | talentra.demo | Stores source system for `job requirement`. | `Internal` |
| `recruitment` | `job_requirement` | `source_record_id` | `VARCHAR(160)` | YES | — | UNIQUE (source_system, source_record_id) | — | — | — | 00000000-0000-4000-8000-000000000101 | Stores source record id for `job requirement`. | `Internal` |
| `recruitment` | `job_requirement` | `row_version` | `INTEGER` | NO | 1 | DEFAULT `1` | — | — | (row_version > 0) | 1 | Optimistic concurrency control counter incremented on updates to prevent lost writes. | `Internal` |
| `recruitment` | `job_requirement` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `recruitment` | `job_requirement` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |
| `recruitment` | `job_requirement` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |
| `recruitment` | `job_requirement` | `updated_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | User account that last modified this record (`NULL` if system-generated). | `Personal` |
| `recruitment` | `job_requirement` | `deleted_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC soft-delete timestamp; non-null indicates logical deletion. | `Internal` |

### `recruitment.job_skill` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((minimum_years IS NULL) OR (minimum_years >= (0)::numeric))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `job_skill` | `job_requirement_id` | `UUID` | NO | — | PK, FK | recruitment.job_requirement(id) | CASCADE | — | 00000000-0000-4000-8000-000000000001 | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `recruitment` | `job_skill` | `skill_id` | `UUID` | NO | — | FK | master.skill(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `skill id` to `master.skill(id)`. | `Internal` |
| `recruitment` | `job_skill` | `is_required` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag controlling or indicating whether is required. | `Internal` |
| `recruitment` | `job_skill` | `minimum_years` | `NUMERIC(4,1)` | YES | — | — | — | — | ((minimum_years IS NULL) OR (minimum_years >= (0)::numeric)) | 1 | Stores minimum years for `job skill`. | `Internal` |

### `recruitment.job_team_member` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((revoked_at IS NULL) OR (revoked_at >= assigned_at))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `job_team_member` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `recruitment.job_team_member`. | `Internal` |
| `recruitment` | `job_team_member` | `tenant_id` | `UUID` | NO | — | FK | recruitment.job_requirement(id); recruitment.job_requirement(tenant_id); tenant.tenant(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `recruitment` | `job_team_member` | `job_requirement_id` | `UUID` | NO | — | FK, UNIQUE (job_requirement_id, user_account_id) | recruitment.job_requirement(id); recruitment.job_requirement(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `recruitment` | `job_team_member` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE (job_requirement_id, user_account_id) | identity.user_account(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `recruitment` | `job_team_member` | `member_role_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | job_member_role.recruiter | Foreign key linking `member role key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `job_team_member` | `assigned_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | ((revoked_at IS NULL) OR (revoked_at >= assigned_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when assigned occurred. | `Internal` |
| `recruitment` | `job_team_member` | `assigned_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `assigned by` to `identity.user_account(id)`. | `Internal` |
| `recruitment` | `job_team_member` | `revoked_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((revoked_at IS NULL) OR (revoked_at >= assigned_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when revoked occurred. | `Internal` |
| `recruitment` | `job_team_member` | `revoked_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `revoked by` to `identity.user_account(id)`. | `Internal` |

### `recruitment.profile_access_event` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `profile_access_event` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `recruitment.profile_access_event`. | `Internal` |
| `recruitment` | `profile_access_event` | `candidate_profile_id` | `UUID` | NO | — | FK | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `recruitment` | `profile_access_event` | `actor_user_id` | `UUID` | NO | — | FK | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `actor user id` to `identity.user_account(id)`. | `Personal` |
| `recruitment` | `profile_access_event` | `tenant_id` | `UUID` | YES | — | FK | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `recruitment` | `profile_access_event` | `access_type_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | profile_access_type.view | Foreign key linking `access type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `profile_access_event` | `purpose_key` | `TEXT` | YES | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | grant_purpose.placement_support | Foreign key linking `purpose key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `profile_access_event` | `credit_ledger_entry_id` | `UUID` | YES | — | FK | billing.wallet_ledger_entry(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `credit ledger entry id` to `billing.wallet_ledger_entry(id)`. | `Internal` |
| `recruitment` | `profile_access_event` | `occurred_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `recruitment` | `profile_access_event` | `metadata` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `recruitment.question_option` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `question_option` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, question_id), UNIQUE (question_id, id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `recruitment.question_option`. | `Internal` |
| `recruitment` | `question_option` | `question_id` | `UUID` | NO | — | FK, UNIQUE (id, question_id), UNIQUE (question_id, display_order), UNIQUE (question_id, id) | recruitment.questionnaire_question(id) | CASCADE | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `question id` to `recruitment.questionnaire_question(id)`. | `Internal` |
| `recruitment` | `question_option` | `option_text` | `VARCHAR(500)` | NO | — | — | — | — | — | Yes, I have used PostgreSQL. | Stores option text for `question option`. | `Internal` |
| `recruitment` | `question_option` | `display_order` | `INTEGER` | NO | 0 | UNIQUE (question_id, display_order), DEFAULT `0` | — | — | — | 1 | Stores display order for `question option`. | `Internal` |

### `recruitment.questionnaire_question` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `questionnaire_question` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (questionnaire_id, id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `recruitment.questionnaire_question`. | `Internal` |
| `recruitment` | `questionnaire_question` | `questionnaire_id` | `UUID` | NO | — | FK, UNIQUE (questionnaire_id, display_order), UNIQUE (questionnaire_id, id) | recruitment.job_questionnaire(id) | CASCADE | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `questionnaire id` to `recruitment.job_questionnaire(id)`. | `Internal` |
| `recruitment` | `questionnaire_question` | `question_text` | `TEXT` | NO | — | — | — | — | — | Describe a project where you used PostgreSQL. | Stores question text for `questionnaire question`. | `Internal` |
| `recruitment` | `questionnaire_question` | `question_type_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | question_type.text | Foreign key linking `question type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `recruitment` | `questionnaire_question` | `display_order` | `INTEGER` | NO | 0 | UNIQUE (questionnaire_id, display_order), DEFAULT `0` | — | — | — | 1 | Stores display order for `questionnaire question`. | `Internal` |
| `recruitment` | `questionnaire_question` | `is_required` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | — | true | Boolean flag controlling or indicating whether is required. | `Internal` |

### `recruitment.saved_job` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `recruitment` | `saved_job` | `candidate_profile_id` | `UUID` | NO | — | PK, FK | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `recruitment` | `saved_job` | `job_requirement_id` | `UUID` | NO | — | FK | recruitment.job_requirement(id) | CASCADE | — | 00000000-0000-4000-8000-000000000001 | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `recruitment` | `saved_job` | `saved_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when saved occurred. | `Internal` |

---

## Schema `sourcing`

External/agency consultant sourcing engagements and candidate submissions.

### `sourcing.consultant_engagement` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((accepted_at IS NULL) OR (responded_at IS NOT NULL))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `sourcing` | `consultant_engagement` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, tenant_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `sourcing.consultant_engagement`. | `Internal` |
| `sourcing` | `consultant_engagement` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (id, tenant_id) | tenant.tenant(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `sourcing` | `consultant_engagement` | `sourcing_request_id` | `UUID` | NO | — | FK, UNIQUE (sourcing_request_id, consultant_user_id) | sourcing.sourcing_request(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `sourcing request id` to `sourcing.sourcing_request(id)`. | `Internal` |
| `sourcing` | `consultant_engagement` | `consultant_user_id` | `UUID` | NO | — | FK, UNIQUE (sourcing_request_id, consultant_user_id) | identity.user_account(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `consultant user id` to `identity.user_account(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id)`. | `Internal` |
| `sourcing` | `consultant_engagement` | `engagement_status_key` | `TEXT` | NO | 'engagement_status.invited'::text | FK, DEFAULT `'engagement_status.invited'::text` | master.lookup_value(lookup_key) | NO ACTION | — | engagement_status.invited | Foreign key linking `engagement status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `sourcing` | `consultant_engagement` | `invited_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when invited occurred. | `Internal` |
| `sourcing` | `consultant_engagement` | `responded_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((accepted_at IS NULL) OR (responded_at IS NOT NULL)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when responded occurred. | `Internal` |
| `sourcing` | `consultant_engagement` | `accepted_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((accepted_at IS NULL) OR (responded_at IS NOT NULL)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when accepted occurred. | `Internal` |
| `sourcing` | `consultant_engagement` | `revoked_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when revoked occurred. | `Internal` |

### `sourcing.outreach_event` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `sourcing` | `outreach_event` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `sourcing.outreach_event`. | `Internal` |
| `sourcing` | `outreach_event` | `tenant_id` | `UUID` | NO | — | FK | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `sourcing` | `outreach_event` | `actor_user_id` | `UUID` | NO | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `actor user id` to `identity.user_account(id)`. | `Personal` |
| `sourcing` | `outreach_event` | `candidate_profile_id` | `UUID` | NO | — | FK | profile.candidate_profile(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `sourcing` | `outreach_event` | `channel_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | outreach_channel.email | Foreign key linking `channel key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `sourcing` | `outreach_event` | `outcome_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | outreach_outcome.sent | Foreign key linking `outcome key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `sourcing` | `outreach_event` | `occurred_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `sourcing` | `outreach_event` | `provider_reference` | `VARCHAR(180)` | YES | — | — | — | — | — | email-delivery/synthetic-0001 | Stores provider reference for `outreach event`. | `Internal` |
| `sourcing` | `outreach_event` | `metadata` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Structured JSONB extension payload for non-indexed attributes. | `Internal` |

### `sourcing.sourced_candidate` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `sourcing` | `sourced_candidate` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `sourcing.sourced_candidate`. | `Internal` |
| `sourcing` | `sourced_candidate` | `tenant_id` | `UUID` | NO | — | FK | sourcing.consultant_engagement(id); sourcing.consultant_engagement(tenant_id); tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `sourcing` | `sourced_candidate` | `consultant_engagement_id` | `UUID` | NO | — | FK, UNIQUE (consultant_engagement_id, candidate_profile_id) | sourcing.consultant_engagement(id); sourcing.consultant_engagement(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `consultant engagement id` to `sourcing.consultant_engagement(id); sourcing.consultant_engagement(tenant_id)`. | `Internal` |
| `sourcing` | `sourced_candidate` | `candidate_profile_id` | `UUID` | NO | — | FK, UNIQUE (consultant_engagement_id, candidate_profile_id) | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `sourcing` | `sourced_candidate` | `sourced_candidate_status_key` | `TEXT` | NO | 'sourced_candidate_status.submitted'::text | FK, DEFAULT `'sourced_candidate_status.submitted'::text` | master.lookup_value(lookup_key) | NO ACTION | — | sourced_candidate_status.submitted | Foreign key linking `sourced candidate status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `sourcing` | `sourced_candidate` | `submitted_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when submitted occurred. | `Internal` |
| `sourcing` | `sourced_candidate` | `reviewed_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when reviewed occurred. | `Internal` |
| `sourcing` | `sourced_candidate` | `reviewed_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `reviewed by` to `identity.user_account(id)`. | `Personal` |
| `sourcing` | `sourced_candidate` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

### `sourcing.sourcing_request` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(target_count > 0)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `sourcing` | `sourcing_request` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, tenant_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `sourcing.sourcing_request`. | `Internal` |
| `sourcing` | `sourcing_request` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (id, tenant_id) | recruitment.job_requirement(id); recruitment.job_requirement(tenant_id); tenant.tenant(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `sourcing` | `sourcing_request` | `job_requirement_id` | `UUID` | NO | — | FK | recruitment.job_requirement(id); recruitment.job_requirement(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `sourcing` | `sourcing_request` | `requester_user_id` | `UUID` | NO | — | FK | identity.user_account(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | NO ACTION; RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `requester user id` to `identity.user_account(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id)`. | `Internal` |
| `sourcing` | `sourcing_request` | `request_status_key` | `TEXT` | NO | 'sourcing_request_status.open'::text | FK, DEFAULT `'sourcing_request_status.open'::text` | master.lookup_value(lookup_key) | NO ACTION | — | sourcing_request_status.open | Foreign key linking `request status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `sourcing` | `sourcing_request` | `brief` | `TEXT` | YES | — | — | — | — | — | Synthetic example for a backend hiring workflow. | Stores brief for `sourcing request`. | `Internal` |
| `sourcing` | `sourcing_request` | `target_count` | `INTEGER` | NO | 1 | DEFAULT `1` | — | — | (target_count > 0) | 1 | Aggregate counter tracking the number of target. | `Internal` |
| `sourcing` | `sourcing_request` | `due_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when due occurred. | `Internal` |
| `sourcing` | `sourcing_request` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `sourcing` | `sourcing_request` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |

---

## Schema `gig`

Separate gig marketplace: worker profiles, availability slots, service offerings, requests, applications, and conflict-free assignments.

### `gig.external_fulfilment_reference` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gig` | `external_fulfilment_reference` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `gig.external_fulfilment_reference`. | `Internal` |
| `gig` | `external_fulfilment_reference` | `gig_assignment_id` | `UUID` | NO | — | FK, UNIQUE | gig.gig_assignment(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `gig assignment id` to `gig.gig_assignment(id)`. | `Internal` |
| `gig` | `external_fulfilment_reference` | `provider_code` | `VARCHAR(80)` | NO | — | UNIQUE (provider_code, external_reference) | — | — | — | CSE | Stores provider code for `external fulfilment reference`. | `Internal` |
| `gig` | `external_fulfilment_reference` | `external_reference` | `VARCHAR(180)` | NO | — | UNIQUE (provider_code, external_reference) | — | — | — | FULFILMENT-SYNTH-2026-001 | Stores external reference for `external fulfilment reference`. | `Internal` |
| `gig` | `external_fulfilment_reference` | `external_status` | `VARCHAR(80)` | YES | — | — | — | — | — | accepted | Stores external status for `external fulfilment reference`. | `Internal` |
| `gig` | `external_fulfilment_reference` | `estimated_earnings` | `NUMERIC(14,2)` | YES | — | — | — | — | — | 1 | Stores estimated earnings for `external fulfilment reference`. | `Internal` |
| `gig` | `external_fulfilment_reference` | `total_earnings` | `NUMERIC(14,2)` | YES | — | — | — | — | — | 1 | Stores total earnings for `external fulfilment reference`. | `Internal` |
| `gig` | `external_fulfilment_reference` | `projected_earnings` | `NUMERIC(14,2)` | YES | — | — | — | — | — | 1 | Stores projected earnings for `external fulfilment reference`. | `Internal` |
| `gig` | `external_fulfilment_reference` | `currency_code` | `CHAR(3)` | YES | — | FK | master.currency(currency_code) | NO ACTION | — | INR | ISO 4217 three-letter currency code. | `Internal` |
| `gig` | `external_fulfilment_reference` | `last_reconciled_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when last reconciled occurred. | `Internal` |
| `gig` | `external_fulfilment_reference` | `raw_payload_hash` | `CHAR(64)` | YES | — | — | — | — | — | a03f9ec563f8ed0f3b01c9292006b903d18526089b13ea7471f701431fe268b6 | Stores raw payload hash for `external fulfilment reference`. | `Sensitive` |
| `gig` | `external_fulfilment_reference` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |

### `gig.gig_application` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gig` | `gig_application` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, tenant_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `gig.gig_application`. | `Internal` |
| `gig` | `gig_application` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (id, tenant_id) | gig.gig_request(id); gig.gig_request(tenant_id); tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `gig` | `gig_application` | `gig_request_id` | `UUID` | NO | — | FK, UNIQUE (gig_request_id, gig_worker_profile_id) | gig.gig_request(id); gig.gig_request(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `gig request id` to `gig.gig_request(id); gig.gig_request(tenant_id)`. | `Internal` |
| `gig` | `gig_application` | `gig_worker_profile_id` | `UUID` | NO | — | FK, UNIQUE (gig_request_id, gig_worker_profile_id) | gig.gig_worker_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `gig worker profile id` to `gig.gig_worker_profile(id)`. | `Personal` |
| `gig` | `gig_application` | `application_status_key` | `TEXT` | NO | 'gig_application_status.applied'::text | FK, DEFAULT `'gig_application_status.applied'::text` | master.lookup_value(lookup_key) | NO ACTION | — | gig_application_status.applied | Foreign key linking `application status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `gig` | `gig_application` | `cover_note` | `TEXT` | YES | — | — | — | — | — | I can share the first draft within two business days and include an accessible source file. | Stores cover note for `gig application`. | `Internal` |
| `gig` | `gig_application` | `applied_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when applied occurred. | `Internal` |
| `gig` | `gig_application` | `reviewed_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when reviewed occurred. | `Internal` |
| `gig` | `gig_application` | `reviewed_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `reviewed by` to `identity.user_account(id)`. | `Personal` |

### `gig.gig_assignment` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(end_at > start_at)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gig` | `gig_assignment` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, tenant_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `gig.gig_assignment`. | `Internal` |
| `gig` | `gig_assignment` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (id, tenant_id) | gig.gig_application(id); gig.gig_application(tenant_id); gig.gig_request(id); gig.gig_request(tenant_id); tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `gig` | `gig_assignment` | `gig_application_id` | `UUID` | NO | — | FK, UNIQUE | gig.gig_application(id); gig.gig_application(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `gig application id` to `gig.gig_application(id); gig.gig_application(tenant_id)`. | `Internal` |
| `gig` | `gig_assignment` | `gig_worker_profile_id` | `UUID` | NO | — | FK | gig.gig_worker_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `gig worker profile id` to `gig.gig_worker_profile(id)`. | `Personal` |
| `gig` | `gig_assignment` | `gig_request_id` | `UUID` | NO | — | FK | gig.gig_request(id); gig.gig_request(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `gig request id` to `gig.gig_request(id); gig.gig_request(tenant_id)`. | `Internal` |
| `gig` | `gig_assignment` | `start_at` | `TIMESTAMPTZ` | NO | — | — | — | — | (end_at > start_at) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when start occurred. | `Internal` |
| `gig` | `gig_assignment` | `end_at` | `TIMESTAMPTZ` | NO | — | — | — | — | (end_at > start_at) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when end occurred. | `Internal` |
| `gig` | `gig_assignment` | `assignment_status_key` | `TEXT` | NO | 'gig_assignment_status.assigned'::text | FK, DEFAULT `'gig_assignment_status.assigned'::text` | master.lookup_value(lookup_key) | NO ACTION | — | gig_assignment_status.assigned | Foreign key linking `assignment status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `gig` | `gig_assignment` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `gig` | `gig_assignment` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |

### `gig.gig_rating` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((rating >= 1) AND (rating <= 5))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gig` | `gig_rating` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `gig.gig_rating`. | `Internal` |
| `gig` | `gig_rating` | `gig_assignment_id` | `UUID` | NO | — | FK, UNIQUE (gig_assignment_id, rater_user_id) | gig.gig_assignment(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `gig assignment id` to `gig.gig_assignment(id)`. | `Internal` |
| `gig` | `gig_rating` | `rater_user_id` | `UUID` | NO | — | FK, UNIQUE (gig_assignment_id, rater_user_id) | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `rater user id` to `identity.user_account(id)`. | `Internal` |
| `gig` | `gig_rating` | `rating` | `SMALLINT` | NO | — | — | — | — | ((rating >= 1) AND (rating <= 5)) | 1 | Stores rating for `gig rating`. | `Internal` |
| `gig` | `gig_rating` | `review_text` | `VARCHAR(1500)` | YES | — | — | — | — | — | Delivered the presentation on time with clear charts and accessible slide layouts. | Stores review text for `gig rating`. | `Internal` |
| `gig` | `gig_rating` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |

### `gig.gig_request` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (5):** `(capacity > 0)`; `(accepted_count >= 0)`; `(price_amount >= (0)::numeric)`; `(end_at > start_at)` ...

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gig` | `gig_request` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, tenant_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `gig.gig_request`. | `Internal` |
| `gig` | `gig_request` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (id, tenant_id) | organisation.organisation(id); organisation.organisation(tenant_id); tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `gig` | `gig_request` | `requester_organisation_id` | `UUID` | NO | — | FK | organisation.organisation(id); organisation.organisation(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `requester organisation id` to `organisation.organisation(id); organisation.organisation(tenant_id)`. | `Internal` |
| `gig` | `gig_request` | `public_id` | `VARCHAR(40)` | NO | — | UNIQUE | — | — | — | TAL-GIG-BLR-2026-001 | Stores public id for `gig request`. | `Internal` |
| `gig` | `gig_request` | `title` | `VARCHAR(200)` | NO | — | — | — | — | — | Prepare a hiring analytics presentation | Stores title for `gig request`. | `Internal` |
| `gig` | `gig_request` | `description` | `TEXT` | NO | — | — | — | — | — | Prepare a 10-slide presentation summarising monthly hiring funnel metrics. | Stores description for `gig request`. | `Internal` |
| `gig` | `gig_request` | `service_category_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | gig_service_category.design | Foreign key linking `service category key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `gig` | `gig_request` | `request_status_key` | `TEXT` | NO | 'gig_request_status.open'::text | FK, DEFAULT `'gig_request_status.open'::text` | master.lookup_value(lookup_key) | NO ACTION | — | gig_request_status.open | Foreign key linking `request status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `gig` | `gig_request` | `start_at` | `TIMESTAMPTZ` | NO | — | — | — | — | (end_at > start_at) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when start occurred. | `Internal` |
| `gig` | `gig_request` | `end_at` | `TIMESTAMPTZ` | NO | — | — | — | — | (end_at > start_at) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when end occurred. | `Internal` |
| `gig` | `gig_request` | `capacity` | `INTEGER` | NO | 1 | DEFAULT `1` | — | — | (capacity > 0); (accepted_count <= capacity) | 1 | Maximum number of concurrent workers allowed for this gig request. | `Personal` |
| `gig` | `gig_request` | `accepted_count` | `INTEGER` | NO | 0 | DEFAULT `0` | — | — | (accepted_count >= 0); (accepted_count <= capacity) | 0 | Current count of accepted gig workers, kept consistent with `capacity` in the same transaction. | `Internal` |
| `gig` | `gig_request` | `pricing_type_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | gig_pricing_type.fixed | Foreign key linking `pricing type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `gig` | `gig_request` | `price_amount` | `NUMERIC(14,2)` | NO | — | — | — | — | (price_amount >= (0)::numeric) | 8000.00 | Stores price amount for `gig request`. | `Sensitive` |
| `gig` | `gig_request` | `currency_code` | `CHAR(3)` | NO | — | FK | master.currency(currency_code) | NO ACTION | — | INR | ISO 4217 three-letter currency code. | `Internal` |
| `gig` | `gig_request` | `external_fulfilment_required` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Stores external fulfilment required for `gig request`. | `Internal` |
| `gig` | `gig_request` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `gig` | `gig_request` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |
| `gig` | `gig_request` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |

### `gig.gig_service_offering` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(rate_amount >= (0)::numeric)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gig` | `gig_service_offering` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `gig.gig_service_offering`. | `Internal` |
| `gig` | `gig_service_offering` | `gig_worker_profile_id` | `UUID` | NO | — | FK | gig.gig_worker_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `gig worker profile id` to `gig.gig_worker_profile(id)`. | `Personal` |
| `gig` | `gig_service_offering` | `category_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | gig_service_category.design | Foreign key linking `category key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `gig` | `gig_service_offering` | `title` | `VARCHAR(180)` | NO | — | — | — | — | — | Hiring analytics presentation design | Stores title for `gig service offering`. | `Internal` |
| `gig` | `gig_service_offering` | `description` | `TEXT` | YES | — | — | — | — | — | Design a concise, accessible presentation for a hiring analytics review. | Stores description for `gig service offering`. | `Internal` |
| `gig` | `gig_service_offering` | `rate_amount` | `NUMERIC(14,2)` | NO | — | — | — | — | (rate_amount >= (0)::numeric) | 1500.00 | Stores rate amount for `gig service offering`. | `Internal` |
| `gig` | `gig_service_offering` | `currency_code` | `CHAR(3)` | NO | — | FK | master.currency(currency_code) | NO ACTION | — | INR | ISO 4217 three-letter currency code. | `Internal` |
| `gig` | `gig_service_offering` | `rate_unit_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | gig_rate_unit.fixed | Foreign key linking `rate unit key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `gig` | `gig_service_offering` | `is_active` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag indicating whether this record is currently active for selection. | `Internal` |
| `gig` | `gig_service_offering` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |

### `gig.gig_worker_profile` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gig` | `gig_worker_profile` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `gig.gig_worker_profile`. | `Internal` |
| `gig` | `gig_worker_profile` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `gig` | `gig_worker_profile` | `public_name` | `VARCHAR(150)` | NO | — | — | — | — | — | Mira Sen (synthetic) | Stores public name for `gig worker profile`. | `Internal` |
| `gig` | `gig_worker_profile` | `bio` | `TEXT` | YES | — | — | — | — | — | Presentation designer in Bengaluru specialising in clear hiring and analytics decks. | Stores bio for `gig worker profile`. | `Personal` |
| `gig` | `gig_worker_profile` | `home_country_code` | `CHAR(2)` | YES | — | FK | master.country(country_code) | NO ACTION | — | IN | Foreign key linking `home country code` to `master.country(country_code)`. | `Internal` |
| `gig` | `gig_worker_profile` | `worker_status_key` | `TEXT` | NO | 'gig_worker_status.active'::text | FK, DEFAULT `'gig_worker_status.active'::text` | master.lookup_value(lookup_key) | NO ACTION | — | gig_worker_status.active | Foreign key linking `worker status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `gig` | `gig_worker_profile` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `gig` | `gig_worker_profile` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |

### `gig.worker_availability` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `(NOT isempty(available_window))`; `(lower_inc(available_window) AND (NOT upper_inc(available_window)))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gig` | `worker_availability` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `gig.worker_availability`. | `Internal` |
| `gig` | `worker_availability` | `gig_worker_profile_id` | `UUID` | NO | — | FK | gig.gig_worker_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `gig worker profile id` to `gig.gig_worker_profile(id)`. | `Personal` |
| `gig` | `worker_availability` | `availability_status_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | gig_availability_status.available | Foreign key linking `availability status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `gig` | `worker_availability` | `available_window` | `TSTZRANGE` | NO | — | — | — | — | (NOT isempty(available_window)); (lower_inc(available_window) AND (NOT upper_inc(available_window))) | ["2026-06-15 09:00:00+05:30","2026-06-15 17:00:00+05:30") | Stores available window for `worker availability`. | `Internal` |
| `gig` | `worker_availability` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |

### `gig.worker_list_entry` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gig` | `worker_list_entry` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `gig.worker_list_entry`. | `Internal` |
| `gig` | `worker_list_entry` | `tenant_id` | `UUID` | NO | — | FK | organisation.organisation(id); organisation.organisation(tenant_id); tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `gig` | `worker_list_entry` | `organisation_id` | `UUID` | NO | — | FK, UNIQUE (organisation_id, gig_worker_profile_id, list_type_key) | organisation.organisation(id); organisation.organisation(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the employer, university, or agency organisation. | `Internal` |
| `gig` | `worker_list_entry` | `gig_worker_profile_id` | `UUID` | NO | — | FK, UNIQUE (organisation_id, gig_worker_profile_id, list_type_key) | gig.gig_worker_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `gig worker profile id` to `gig.gig_worker_profile(id)`. | `Personal` |
| `gig` | `worker_list_entry` | `list_type_key` | `TEXT` | NO | — | FK, UNIQUE (organisation_id, gig_worker_profile_id, list_type_key) | master.lookup_value(lookup_key) | NO ACTION | — | gig_worker_list_type.favourite | Foreign key linking `list type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `gig` | `worker_list_entry` | `note` | `VARCHAR(500)` | YES | — | — | — | — | — | Strong presentation design and reliable delivery. | Stores note for `worker list entry`. | `Internal` |
| `gig` | `worker_list_entry` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |

---

## Schema `billing`

Commercial wallet ledgers (append-only), idempotent transactions, invoices, payments, and subscriptions.

### `billing.invoice` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (3):** `(subtotal >= (0)::numeric)`; `(tax_amount >= (0)::numeric)`; `(total_amount >= (0)::numeric)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `billing` | `invoice` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `billing.invoice`. | `Internal` |
| `billing` | `invoice` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (tenant_id, invoice_number) | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `billing` | `invoice` | `invoice_number` | `VARCHAR(80)` | NO | — | UNIQUE (tenant_id, invoice_number) | — | — | — | NILA-INV-2026-001 | Stores invoice number for `invoice`. | `Sensitive` |
| `billing` | `invoice` | `invoice_status_key` | `TEXT` | NO | 'invoice_status.issued'::text | FK, DEFAULT `'invoice_status.issued'::text` | master.lookup_value(lookup_key) | NO ACTION | — | invoice_status.issued | Foreign key linking `invoice status key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `billing` | `invoice` | `subtotal` | `NUMERIC(14,2)` | NO | — | — | — | — | (subtotal >= (0)::numeric) | 1 | Stores subtotal for `invoice`. | `Internal` |
| `billing` | `invoice` | `tax_amount` | `NUMERIC(14,2)` | NO | 0 | DEFAULT `0` | — | — | (tax_amount >= (0)::numeric) | 750000.00 | Stores tax amount for `invoice`. | `Sensitive` |
| `billing` | `invoice` | `total_amount` | `NUMERIC(14,2)` | NO | — | — | — | — | (total_amount >= (0)::numeric) | 750000.00 | Stores total amount for `invoice`. | `Sensitive` |
| `billing` | `invoice` | `currency_code` | `CHAR(3)` | NO | — | FK | master.currency(currency_code) | NO ACTION | — | INR | ISO 4217 three-letter currency code. | `Sensitive` |
| `billing` | `invoice` | `issued_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when issued occurred. | `Internal` |
| `billing` | `invoice` | `due_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when due occurred. | `Internal` |

### `billing.payment_order` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(amount > (0)::numeric)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `billing` | `payment_order` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `billing.payment_order`. | `Internal` |
| `billing` | `payment_order` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (tenant_id, idempotency_key) | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `billing` | `payment_order` | `provider_code` | `VARCHAR(60)` | NO | — | UNIQUE (provider_code, provider_order_ref) | — | — | — | CSE | Stores provider code for `payment order`. | `Internal` |
| `billing` | `payment_order` | `provider_order_ref` | `VARCHAR(180)` | YES | — | UNIQUE (provider_code, provider_order_ref) | — | — | — | test-order-2026-0001 | Stores provider order ref for `payment order`. | `Internal` |
| `billing` | `payment_order` | `amount` | `NUMERIC(14,2)` | NO | — | — | — | — | (amount > (0)::numeric) | 1 | Stores amount for `payment order`. | `Sensitive` |
| `billing` | `payment_order` | `currency_code` | `CHAR(3)` | NO | — | FK | master.currency(currency_code) | NO ACTION | — | INR | ISO 4217 three-letter currency code. | `Sensitive` |
| `billing` | `payment_order` | `payment_status_key` | `TEXT` | NO | 'payment_status.created'::text | FK, DEFAULT `'payment_status.created'::text` | master.lookup_value(lookup_key) | NO ACTION | — | payment_status.created | Foreign key linking `payment status key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `billing` | `payment_order` | `idempotency_key` | `VARCHAR(160)` | NO | — | UNIQUE (tenant_id, idempotency_key) | — | — | — | payment-order-2026-0001 | Caller-supplied deduplication key ensuring retries never create duplicate financial or workflow side effects. | `Internal` |
| `billing` | `payment_order` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `billing` | `payment_order` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |

### `billing.refund` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(amount > (0)::numeric)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `billing` | `refund` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `billing.refund`. | `Internal` |
| `billing` | `refund` | `payment_order_id` | `UUID` | NO | — | FK | billing.payment_order(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `payment order id` to `billing.payment_order(id)`. | `Sensitive` |
| `billing` | `refund` | `amount` | `NUMERIC(14,2)` | NO | — | — | — | — | (amount > (0)::numeric) | 1 | Stores amount for `refund`. | `Sensitive` |
| `billing` | `refund` | `currency_code` | `CHAR(3)` | NO | — | FK | master.currency(currency_code) | NO ACTION | — | INR | ISO 4217 three-letter currency code. | `Sensitive` |
| `billing` | `refund` | `refund_status_key` | `TEXT` | NO | 'refund_status.requested'::text | FK, DEFAULT `'refund_status.requested'::text` | master.lookup_value(lookup_key) | NO ACTION | — | refund_status.requested | Foreign key linking `refund status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `billing` | `refund` | `provider_ref` | `VARCHAR(180)` | YES | — | — | — | — | — | test-refund-2026-0001 | Stores provider ref for `refund`. | `Internal` |
| `billing` | `refund` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |

### `billing.subscription_plan` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `(monthly_price >= (0)::numeric)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `billing` | `subscription_plan` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `billing.subscription_plan`. | `Internal` |
| `billing` | `subscription_plan` | `plan_code` | `VARCHAR(60)` | NO | — | UNIQUE | — | — | — | CSE | Stores plan code for `subscription plan`. | `Internal` |
| `billing` | `subscription_plan` | `plan_name` | `VARCHAR(120)` | NO | — | — | — | — | — | Growth Hiring Plan | Stores plan name for `subscription plan`. | `Internal` |
| `billing` | `subscription_plan` | `monthly_price` | `NUMERIC(14,2)` | NO | — | — | — | — | (monthly_price >= (0)::numeric) | 750000.00 | Stores monthly price for `subscription plan`. | `Sensitive` |
| `billing` | `subscription_plan` | `currency_code` | `CHAR(3)` | NO | — | FK | master.currency(currency_code) | NO ACTION | — | INR | ISO 4217 three-letter currency code. | `Sensitive` |
| `billing` | `subscription_plan` | `entitlements` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores entitlements for `subscription plan`. | `Internal` |
| `billing` | `subscription_plan` | `is_active` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag indicating whether this record is currently active for selection. | `Internal` |

### `billing.wallet` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(available_balance >= (0)::numeric)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `billing` | `wallet` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, tenant_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `billing.wallet`. | `Internal` |
| `billing` | `wallet` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (id, tenant_id), UNIQUE (tenant_id, currency_code) | organisation.organisation(id); organisation.organisation(tenant_id); tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `billing` | `wallet` | `owner_organisation_id` | `UUID` | YES | — | FK | organisation.organisation(id); organisation.organisation(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `owner organisation id` to `organisation.organisation(id); organisation.organisation(tenant_id)`. | `Internal` |
| `billing` | `wallet` | `currency_code` | `CHAR(3)` | NO | — | FK, UNIQUE (tenant_id, currency_code) | master.currency(currency_code) | NO ACTION | — | INR | ISO 4217 three-letter currency code. | `Sensitive` |
| `billing` | `wallet` | `wallet_status_key` | `TEXT` | NO | 'wallet_status.active'::text | FK, DEFAULT `'wallet_status.active'::text` | master.lookup_value(lookup_key) | NO ACTION | — | wallet_status.active | Foreign key linking `wallet status key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `billing` | `wallet` | `available_balance` | `NUMERIC(16,2)` | NO | 0 | DEFAULT `0` | — | — | (available_balance >= (0)::numeric) | 50000.00 | Stores available balance for `wallet`. | `Sensitive` |
| `billing` | `wallet` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `billing` | `wallet` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |

### `billing.wallet_ledger_entry` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (3):** `(amount <> (0)::numeric)`; `(balance_after >= (0)::numeric)`; `(request_hash ~ '^[0-9a-f]{64}$'::text)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `billing` | `wallet_ledger_entry` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, wallet_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `billing.wallet_ledger_entry`. | `Internal` |
| `billing` | `wallet_ledger_entry` | `wallet_id` | `UUID` | NO | — | FK, UNIQUE (id, wallet_id), UNIQUE (wallet_id, idempotency_key) | billing.wallet(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `wallet id` to `billing.wallet(id)`. | `Sensitive` |
| `billing` | `wallet_ledger_entry` | `entry_type_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | wallet_entry_type.debit | Foreign key linking `entry type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `billing` | `wallet_ledger_entry` | `amount` | `NUMERIC(16,2)` | NO | — | — | — | — | (amount <> (0)::numeric) | -1500.00 | Stores amount for `wallet ledger entry`. | `Sensitive` |
| `billing` | `wallet_ledger_entry` | `balance_after` | `NUMERIC(16,2)` | NO | — | — | — | — | (balance_after >= (0)::numeric) | 48500.00 | Stores balance after for `wallet ledger entry`. | `Sensitive` |
| `billing` | `wallet_ledger_entry` | `idempotency_key` | `VARCHAR(160)` | NO | — | UNIQUE (wallet_id, idempotency_key) | — | — | — | invoice-payment-2026-0001 | Caller-supplied deduplication key ensuring retries never create duplicate financial or workflow side effects. | `Internal` |
| `billing` | `wallet_ledger_entry` | `request_hash` | `CHAR(64)` | NO | — | — | — | — | (request_hash ~ '^[0-9a-f]{64}$'::text) | f0a6a5e7502f059c5adb469d16d32b2f5a1da51c2726b0b09458d2959f463fa7 | Stores request hash for `wallet ledger entry`. | `Sensitive` |
| `billing` | `wallet_ledger_entry` | `reference_type` | `VARCHAR(80)` | YES | — | — | — | — | — | invoice_payment | Stores reference type for `wallet ledger entry`. | `Internal` |
| `billing` | `wallet_ledger_entry` | `reference_id` | `VARCHAR(180)` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000101 | Stores reference id for `wallet ledger entry`. | `Internal` |
| `billing` | `wallet_ledger_entry` | `reversal_of_id` | `UUID` | YES | — | FK | billing.wallet_ledger_entry(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `reversal of id` to `billing.wallet_ledger_entry(id)`. | `Internal` |
| `billing` | `wallet_ledger_entry` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `billing` | `wallet_ledger_entry` | `created_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | User account that created this record (`NULL` if system-generated). | `Personal` |

---

## Schema `licensing`

Tenant feature entitlements, seat allocations, and registered device limits.

### `licensing.licence` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `(maximum_users > 0)`; `(maximum_devices_per_user > 0)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `licensing` | `licence` | `id` | `UUID` | NO | gen_random_uuid() | PK, UNIQUE (id, tenant_id), DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `licensing.licence`. | `Internal` |
| `licensing` | `licence` | `tenant_id` | `UUID` | NO | — | FK, UNIQUE (id, tenant_id) | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `licensing` | `licence` | `plan_id` | `UUID` | NO | — | FK | billing.subscription_plan(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `plan id` to `billing.subscription_plan(id)`. | `Internal` |
| `licensing` | `licence` | `licence_status_key` | `TEXT` | NO | 'licence_status.active'::text | FK, DEFAULT `'licence_status.active'::text` | master.lookup_value(lookup_key) | NO ACTION | — | licence_status.active | Foreign key linking `licence status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `licensing` | `licence` | `maximum_users` | `INTEGER` | NO | — | — | — | — | (maximum_users > 0) | 750000.00 | Stores maximum users for `licence`. | `Internal` |
| `licensing` | `licence` | `maximum_devices_per_user` | `INTEGER` | NO | 2 | DEFAULT `2` | — | — | (maximum_devices_per_user > 0) | 750000.00 | Stores maximum devices per user for `licence`. | `Internal` |
| `licensing` | `licence` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |

### `licensing.registered_device` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `licensing` | `registered_device` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `licensing.registered_device`. | `Internal` |
| `licensing` | `registered_device` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE (user_account_id, device_fingerprint_hash) | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `licensing` | `registered_device` | `device_fingerprint_hash` | `CHAR(64)` | NO | — | UNIQUE (user_account_id, device_fingerprint_hash) | — | — | — | 16f5ce9d136105069a980b068127e2662681684efc1623dd85cac84c333119da | Stores device fingerprint hash for `registered device`. | `Sensitive` |
| `licensing` | `registered_device` | `device_type_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | device_type.desktop | Foreign key linking `device type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `licensing` | `registered_device` | `device_name` | `VARCHAR(160)` | YES | — | — | — | — | — | Windows laptop | Stores device name for `registered device`. | `Internal` |
| `licensing` | `registered_device` | `first_seen_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when first seen occurred. | `Internal` |
| `licensing` | `registered_device` | `last_seen_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when last seen occurred. | `Internal` |
| `licensing` | `registered_device` | `revoked_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when revoked occurred. | `Internal` |

### `licensing.seat_allocation` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((released_at IS NULL) OR (released_at >= allocated_at))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `licensing` | `seat_allocation` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `licensing.seat_allocation`. | `Internal` |
| `licensing` | `seat_allocation` | `tenant_id` | `UUID` | NO | — | FK | licensing.licence(id); licensing.licence(tenant_id); tenant.tenant(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `licensing` | `seat_allocation` | `licence_id` | `UUID` | NO | — | FK, UNIQUE (licence_id, user_account_id) | licensing.licence(id); licensing.licence(tenant_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `licence id` to `licensing.licence(id); licensing.licence(tenant_id)`. | `Internal` |
| `licensing` | `seat_allocation` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE (licence_id, user_account_id) | identity.user_account(id); tenant.tenant_membership(tenant_id); tenant.tenant_membership(user_account_id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `licensing` | `seat_allocation` | `allocated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | ((released_at IS NULL) OR (released_at >= allocated_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when allocated occurred. | `Internal` |
| `licensing` | `seat_allocation` | `released_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((released_at IS NULL) OR (released_at >= allocated_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when released occurred. | `Internal` |
| `licensing` | `seat_allocation` | `allocated_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `allocated by` to `identity.user_account(id)`. | `Internal` |

### `licensing.subscription_period` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `(period_end > period_start)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `licensing` | `subscription_period` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `licensing.subscription_period`. | `Internal` |
| `licensing` | `subscription_period` | `licence_id` | `UUID` | NO | — | FK | licensing.licence(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `licence id` to `licensing.licence(id)`. | `Internal` |
| `licensing` | `subscription_period` | `period_start` | `TIMESTAMPTZ` | NO | — | — | — | — | (period_end > period_start) | 2026-06-15 09:00:00+05:30 | Stores period start for `subscription period`. | `Internal` |
| `licensing` | `subscription_period` | `period_end` | `TIMESTAMPTZ` | NO | — | — | — | — | (period_end > period_start) | 2026-06-15 09:00:00+05:30 | Stores period end for `subscription period`. | `Internal` |
| `licensing` | `subscription_period` | `period_status_key` | `TEXT` | NO | 'subscription_period_status.active'::text | FK, DEFAULT `'subscription_period_status.active'::text` | master.lookup_value(lookup_key) | NO ACTION | — | subscription_period_status.active | Foreign key linking `period status key` to `master.lookup_value(lookup_key)`. | `Internal` |

### `licensing.user_session` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `licensing` | `user_session` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `licensing.user_session`. | `Internal` |
| `licensing` | `user_session` | `user_account_id` | `UUID` | NO | — | FK | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `licensing` | `user_session` | `registered_device_id` | `UUID` | NO | — | FK | licensing.registered_device(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `registered device id` to `licensing.registered_device(id)`. | `Internal` |
| `licensing` | `user_session` | `tenant_id` | `UUID` | YES | — | FK | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `licensing` | `user_session` | `started_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when started occurred. | `Internal` |
| `licensing` | `user_session` | `last_activity_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when last activity occurred. | `Internal` |
| `licensing` | `user_session` | `ended_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when ended occurred. | `Internal` |
| `licensing` | `user_session` | `end_reason_key` | `TEXT` | YES | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | session_end_reason.logout | Foreign key linking `end reason key` to `master.lookup_value(lookup_key)`. | `Sensitive` |
| `licensing` | `user_session` | `ip_address` | `INET` | YES | — | — | — | — | — | [redacted synthetic address] | Stores ip address for `user session`. | `Sensitive` |
| `licensing` | `user_session` | `user_agent` | `VARCHAR(500)` | YES | — | — | — | — | — | Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/131 | Stores user agent for `user session`. | `Internal` |

---

## Schema `communication`

Notification templates, user preferences, outbox messages, and delivery tracking.

### `communication.notification_delivery` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `communication` | `notification_delivery` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `communication.notification_delivery`. | `Internal` |
| `communication` | `notification_delivery` | `user_account_id` | `UUID` | NO | — | FK | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `communication` | `notification_delivery` | `notification_type_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | notification_type.application_update | Foreign key linking `notification type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `communication` | `notification_delivery` | `channel_key` | `TEXT` | NO | — | FK | master.lookup_value(lookup_key) | NO ACTION | — | notification_channel.email | Foreign key linking `channel key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `communication` | `notification_delivery` | `delivery_status_key` | `TEXT` | NO | 'notification_delivery_status.queued'::text | FK, DEFAULT `'notification_delivery_status.queued'::text` | master.lookup_value(lookup_key) | NO ACTION | — | notification_delivery_status.queued | Foreign key linking `delivery status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `communication` | `notification_delivery` | `provider_code` | `VARCHAR(80)` | YES | — | — | — | — | — | CSE | Stores provider code for `notification delivery`. | `Internal` |
| `communication` | `notification_delivery` | `provider_message_ref` | `VARCHAR(180)` | YES | — | — | — | — | — | message/synthetic-0001 | Stores provider message ref for `notification delivery`. | `Internal` |
| `communication` | `notification_delivery` | `template_key` | `VARCHAR(120)` | YES | — | — | — | — | — | application_status_update | Controlled vocabulary key from `master.lookup_value` representing template. | `Internal` |
| `communication` | `notification_delivery` | `payload_metadata` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores payload metadata for `notification delivery`. | `Internal` |
| `communication` | `notification_delivery` | `queued_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when queued occurred. | `Internal` |
| `communication` | `notification_delivery` | `sent_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when sent occurred. | `Internal` |
| `communication` | `notification_delivery` | `delivered_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when delivered occurred. | `Internal` |
| `communication` | `notification_delivery` | `failed_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when failed occurred. | `Internal` |
| `communication` | `notification_delivery` | `failure_code` | `VARCHAR(120)` | YES | — | — | — | — | — | CSE | Stores failure code for `notification delivery`. | `Internal` |
| `communication` | `notification_delivery` | `retain_until` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | Stores retain until for `notification delivery`. | `Internal` |

### `communication.notification_preference` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `communication` | `notification_preference` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `communication.notification_preference`. | `Internal` |
| `communication` | `notification_preference` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE (user_account_id, notification_type_key, channel_key) | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `communication` | `notification_preference` | `notification_type_key` | `TEXT` | NO | — | FK, UNIQUE (user_account_id, notification_type_key, channel_key) | master.lookup_value(lookup_key) | NO ACTION | — | notification_type.application_update | Foreign key linking `notification type key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `communication` | `notification_preference` | `channel_key` | `TEXT` | NO | — | FK, UNIQUE (user_account_id, notification_type_key, channel_key) | master.lookup_value(lookup_key) | NO ACTION | — | notification_channel.email | Foreign key linking `channel key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `communication` | `notification_preference` | `is_enabled` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag controlling or indicating whether is enabled. | `Internal` |
| `communication` | `notification_preference` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |

---

## Schema `integration`

External webhook endpoints, inbound/outbound sync jobs, and API integration logs.

### `integration.external_record_map` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `((sync_direction)::text = ANY ((ARRAY['inbound'::character varying, 'outbound'::character varying, 'bidirectional'::character varying])::text[]))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `integration` | `external_record_map` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `integration.external_record_map`. | `Internal` |
| `integration` | `external_record_map` | `source_system` | `VARCHAR(80)` | NO | — | UNIQUE (source_system, entity_type, internal_record_id), UNIQUE (source_system, entity_type, source_record_id) | — | — | — | talentra.demo | Stores source system for `external record map`. | `Internal` |
| `integration` | `external_record_map` | `entity_type` | `VARCHAR(80)` | NO | — | UNIQUE (source_system, entity_type, internal_record_id), UNIQUE (source_system, entity_type, source_record_id) | — | — | — | application | Stores entity type for `external record map`. | `Internal` |
| `integration` | `external_record_map` | `source_record_id` | `VARCHAR(180)` | NO | — | UNIQUE (source_system, entity_type, source_record_id) | — | — | — | 00000000-0000-4000-8000-000000000101 | Stores source record id for `external record map`. | `Internal` |
| `integration` | `external_record_map` | `internal_record_id` | `UUID` | NO | — | UNIQUE (source_system, entity_type, internal_record_id) | — | — | — | 00000000-0000-4000-8000-000000000001 | Stores internal record id for `external record map`. | `Internal` |
| `integration` | `external_record_map` | `sync_direction` | `VARCHAR(20)` | NO | — | — | — | — | ((sync_direction)::text = ANY ((ARRAY['inbound'::character varying, 'outbound'::character varying, 'bidirectional'::character varying])::text[])) | outbound | Stores sync direction for `external record map`. | `Internal` |
| `integration` | `external_record_map` | `source_updated_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when source updated occurred. | `Internal` |
| `integration` | `external_record_map` | `last_synced_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when last synced occurred. | `Internal` |
| `integration` | `external_record_map` | `source_payload_hash` | `CHAR(64)` | YES | — | — | — | — | — | 65b4b8cc1b965f4f3acf874d963e3a70000d7f10ff527f59cae06fd0f27c7d01 | Stores source payload hash for `external record map`. | `Sensitive` |
| `integration` | `external_record_map` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `integration` | `external_record_map` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |

### `integration.inbox_event` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `integration` | `inbox_event` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `integration.inbox_event`. | `Internal` |
| `integration` | `inbox_event` | `provider_code` | `VARCHAR(80)` | NO | — | UNIQUE (provider_code, provider_event_id) | — | — | — | CSE | Stores provider code for `inbox event`. | `Internal` |
| `integration` | `inbox_event` | `provider_event_id` | `VARCHAR(180)` | NO | — | UNIQUE (provider_code, provider_event_id) | — | — | — | 00000000-0000-4000-8000-000000000101 | Stores provider event id for `inbox event`. | `Internal` |
| `integration` | `inbox_event` | `event_type` | `VARCHAR(120)` | NO | — | — | — | — | — | payment.succeeded | Stores event type for `inbox event`. | `Internal` |
| `integration` | `inbox_event` | `payload_hash` | `CHAR(64)` | NO | — | — | — | — | — | 2b64d27154b69549907ea88b9af59662e416df21f6465ae71069379dbd619f51 | Stores payload hash for `inbox event`. | `Sensitive` |
| `integration` | `inbox_event` | `payload` | `JSONB` | NO | — | — | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores payload for `inbox event`. | `Internal` |
| `integration` | `inbox_event` | `inbox_status_key` | `TEXT` | NO | 'inbox_status.received'::text | FK, DEFAULT `'inbox_status.received'::text` | master.lookup_value(lookup_key) | NO ACTION | — | inbox_status.received | Foreign key linking `inbox status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `integration` | `inbox_event` | `received_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when received occurred. | `Internal` |
| `integration` | `inbox_event` | `processed_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when processed occurred. | `Internal` |
| `integration` | `inbox_event` | `last_error` | `VARCHAR(1000)` | YES | — | — | — | — | — | Retry scheduled after provider timeout. | Stores last error for `inbox event`. | `Internal` |

### `integration.outbox_event` (BASE TABLE)

- **Security:** RLS: Disabled
- **Table Checks (1):** `(attempt_count >= 0)`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `integration` | `outbox_event` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `integration.outbox_event`. | `Internal` |
| `integration` | `outbox_event` | `aggregate_type` | `VARCHAR(100)` | NO | — | — | — | — | — | application | Stores aggregate type for `outbox event`. | `Internal` |
| `integration` | `outbox_event` | `aggregate_id` | `VARCHAR(180)` | NO | — | — | — | — | — | 00000000-0000-4000-8000-000000000101 | Stores aggregate id for `outbox event`. | `Internal` |
| `integration` | `outbox_event` | `event_type` | `VARCHAR(120)` | NO | — | — | — | — | — | application.submitted | Stores event type for `outbox event`. | `Internal` |
| `integration` | `outbox_event` | `idempotency_key` | `VARCHAR(180)` | NO | — | UNIQUE | — | — | — | application.submitted.synthetic-0001 | Caller-supplied deduplication key ensuring retries never create duplicate financial or workflow side effects. | `Internal` |
| `integration` | `outbox_event` | `payload` | `JSONB` | NO | — | — | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores payload for `outbox event`. | `Internal` |
| `integration` | `outbox_event` | `outbox_status_key` | `TEXT` | NO | 'outbox_status.pending'::text | FK, DEFAULT `'outbox_status.pending'::text` | master.lookup_value(lookup_key) | NO ACTION | — | outbox_status.pending | Foreign key linking `outbox status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `integration` | `outbox_event` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `integration` | `outbox_event` | `available_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when available occurred. | `Internal` |
| `integration` | `outbox_event` | `attempt_count` | `INTEGER` | NO | 0 | DEFAULT `0` | — | — | (attempt_count >= 0) | 1 | Aggregate counter tracking the number of attempt. | `Internal` |
| `integration` | `outbox_event` | `locked_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when locked occurred. | `Internal` |
| `integration` | `outbox_event` | `processed_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when processed occurred. | `Internal` |
| `integration` | `outbox_event` | `last_error` | `VARCHAR(1000)` | YES | — | — | — | — | — | Retry scheduled after provider timeout. | Stores last error for `outbox event`. | `Internal` |

### `integration.sync_conflict` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `integration` | `sync_conflict` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `integration.sync_conflict`. | `Internal` |
| `integration` | `sync_conflict` | `source_system` | `VARCHAR(80)` | NO | — | — | — | — | — | talentra.demo | Stores source system for `sync conflict`. | `Internal` |
| `integration` | `sync_conflict` | `entity_type` | `VARCHAR(80)` | NO | — | — | — | — | — | candidate_profile | Stores entity type for `sync conflict`. | `Internal` |
| `integration` | `sync_conflict` | `source_record_id` | `VARCHAR(180)` | NO | — | — | — | — | — | 00000000-0000-4000-8000-000000000101 | Stores source record id for `sync conflict`. | `Internal` |
| `integration` | `sync_conflict` | `internal_record_id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Stores internal record id for `sync conflict`. | `Internal` |
| `integration` | `sync_conflict` | `conflict_type` | `VARCHAR(80)` | NO | — | — | — | — | — | updated_at_mismatch | Stores conflict type for `sync conflict`. | `Internal` |
| `integration` | `sync_conflict` | `source_payload` | `JSONB` | NO | — | — | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores source payload for `sync conflict`. | `Internal` |
| `integration` | `sync_conflict` | `internal_snapshot` | `JSONB` | NO | — | — | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores internal snapshot for `sync conflict`. | `Internal` |
| `integration` | `sync_conflict` | `resolution_code` | `VARCHAR(80)` | YES | — | — | — | — | — | CSE | Stores resolution code for `sync conflict`. | `Internal` |
| `integration` | `sync_conflict` | `resolved_by` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `resolved by` to `identity.user_account(id)`. | `Internal` |
| `integration` | `sync_conflict` | `detected_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when detected occurred. | `Internal` |
| `integration` | `sync_conflict` | `resolved_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when resolved occurred. | `Internal` |

### `integration.sync_event` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `integration` | `sync_event` | `id` | `BIGINT` | NO | — | PK, IDENTITY | — | — | — | 1001 | Surrogate `BIGINT` primary key for `integration.sync_event`. | `Internal` |
| `integration` | `sync_event` | `source_system` | `VARCHAR(80)` | NO | — | — | — | — | — | talentra.demo | Stores source system for `sync event`. | `Internal` |
| `integration` | `sync_event` | `entity_type` | `VARCHAR(80)` | NO | — | — | — | — | — | job_requirement | Stores entity type for `sync event`. | `Internal` |
| `integration` | `sync_event` | `source_record_id` | `VARCHAR(180)` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000101 | Stores source record id for `sync event`. | `Internal` |
| `integration` | `sync_event` | `direction` | `VARCHAR(20)` | NO | — | — | — | — | — | outbound | Stores direction for `sync event`. | `Internal` |
| `integration` | `sync_event` | `outcome_code` | `VARCHAR(60)` | NO | — | — | — | — | — | CSE | Stores outcome code for `sync event`. | `Internal` |
| `integration` | `sync_event` | `occurred_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the audited or logged event occurred. | `Internal` |
| `integration` | `sync_event` | `details` | `JSONB` | NO | '{}'::jsonb | DEFAULT `'{}'::jsonb` | — | — | — | {"source":"synthetic-demo","purpose":"job_application"} | Stores details for `sync event`. | `Internal` |

---

## Schema `analytics`

Read-optimized reporting views and pre-aggregated pipeline/marketplace metrics.

### `analytics.v_application_pipeline` (VIEW)

- **Security:** VIEW (inherits underlying RLS)

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `analytics` | `v_application_pipeline` | `tenant_id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `analytics` | `v_application_pipeline` | `job_requirement_id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `analytics` | `v_application_pipeline` | `title` | `VARCHAR(200)` | YES | — | — | — | — | — | Graduate Software Engineer | Stores title for `v application pipeline`. | `Internal` |
| `analytics` | `v_application_pipeline` | `application_status_key` | `TEXT` | YES | — | — | — | — | — | application_status.applied | Controlled vocabulary key from `master.lookup_value` representing application status. | `Internal` |
| `analytics` | `v_application_pipeline` | `application_count` | `BIGINT` | YES | — | — | — | — | — | 1 | Aggregate counter tracking the number of application. | `Internal` |
| `analytics` | `v_application_pipeline` | `first_application_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when first application occurred. | `Internal` |
| `analytics` | `v_application_pipeline` | `latest_application_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when latest application occurred. | `Internal` |

### `analytics.v_gig_request_capacity` (VIEW)

- **Security:** VIEW (inherits underlying RLS)

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `analytics` | `v_gig_request_capacity` | `tenant_id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `analytics` | `v_gig_request_capacity` | `gig_request_id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Stores gig request id for `v gig request capacity`. | `Internal` |
| `analytics` | `v_gig_request_capacity` | `title` | `VARCHAR(200)` | YES | — | — | — | — | — | Graduate Software Engineer | Stores title for `v gig request capacity`. | `Internal` |
| `analytics` | `v_gig_request_capacity` | `capacity` | `INTEGER` | YES | — | — | — | — | — | 1 | Maximum number of concurrent workers allowed for this gig request. | `Personal` |
| `analytics` | `v_gig_request_capacity` | `accepted_count` | `INTEGER` | YES | — | — | — | — | — | 1 | Current count of accepted gig workers, kept consistent with `capacity` in the same transaction. | `Internal` |
| `analytics` | `v_gig_request_capacity` | `remaining_capacity` | `INTEGER` | YES | — | — | — | — | — | 1 | Stores remaining capacity for `v gig request capacity`. | `Personal` |
| `analytics` | `v_gig_request_capacity` | `request_status_key` | `TEXT` | YES | — | — | — | — | — | gig_request_status.open | Controlled vocabulary key from `master.lookup_value` representing request status. | `Internal` |
| `analytics` | `v_gig_request_capacity` | `start_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when start occurred. | `Internal` |
| `analytics` | `v_gig_request_capacity` | `end_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when end occurred. | `Internal` |

### `analytics.v_job_funnel` (VIEW)

- **Security:** VIEW (inherits underlying RLS)

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `analytics` | `v_job_funnel` | `tenant_id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `analytics` | `v_job_funnel` | `job_requirement_id` | `UUID` | YES | — | — | — | — | — | 00000000-0000-4000-8000-000000000001 | Reference to the job requisition in `recruitment.job_requirement`. | `Internal` |
| `analytics` | `v_job_funnel` | `total_applications` | `BIGINT` | YES | — | — | — | — | — | 1 | Stores total applications for `v job funnel`. | `Internal` |
| `analytics` | `v_job_funnel` | `shortlisted` | `BIGINT` | YES | — | — | — | — | — | 1 | Stores shortlisted for `v job funnel`. | `Internal` |
| `analytics` | `v_job_funnel` | `interviews` | `BIGINT` | YES | — | — | — | — | — | 1 | Stores interviews for `v job funnel`. | `Internal` |
| `analytics` | `v_job_funnel` | `offers` | `BIGINT` | YES | — | — | — | — | — | 1 | Stores offers for `v job funnel`. | `Internal` |
| `analytics` | `v_job_funnel` | `joined` | `BIGINT` | YES | — | — | — | — | — | 1 | Stores joined for `v job funnel`. | `Internal` |

---

## Schema `support`

Customer support tickets, messages, and escalation metadata.

### `support.faq_article` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `support` | `faq_article` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `support.faq_article`. | `Internal` |
| `support` | `faq_article` | `article_key` | `VARCHAR(120)` | NO | — | UNIQUE | — | — | — | candidate-profile-privacy | Controlled vocabulary key from `master.lookup_value` representing article. | `Internal` |
| `support` | `faq_article` | `language_code` | `VARCHAR(15)` | NO | 'en'::character varying | DEFAULT `'en'::character varying` | — | — | — | en | Stores language code for `faq article`. | `Internal` |
| `support` | `faq_article` | `title` | `VARCHAR(240)` | NO | — | — | — | — | — | Graduate Software Engineer | Stores title for `faq article`. | `Internal` |
| `support` | `faq_article` | `body_markdown` | `TEXT` | NO | — | — | — | — | — | Contact details are shared only for the purpose and tenant approved by the candidate. | Stores body markdown for `faq article`. | `Internal` |
| `support` | `faq_article` | `is_published` | `BOOLEAN` | NO | false | DEFAULT `false` | — | — | — | true | Boolean flag controlling or indicating whether is published. | `Internal` |
| `support` | `faq_article` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `support` | `faq_article` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |

### `support.support_ticket` (BASE TABLE)

- **Security:** RLS: Enabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `support` | `support_ticket` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `support.support_ticket`. | `Internal` |
| `support` | `support_ticket` | `tenant_id` | `UUID` | YES | — | FK | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `support` | `support_ticket` | `requester_user_id` | `UUID` | NO | — | FK | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `requester user id` to `identity.user_account(id)`. | `Internal` |
| `support` | `support_ticket` | `subject` | `VARCHAR(200)` | NO | — | — | — | — | — | Candidate cannot view application status | Stores subject for `support ticket`. | `Internal` |
| `support` | `support_ticket` | `description` | `TEXT` | NO | — | — | — | — | — | Synthetic example for a backend hiring workflow. | Stores description for `support ticket`. | `Internal` |
| `support` | `support_ticket` | `ticket_status_key` | `TEXT` | NO | 'ticket_status.open'::text | FK, DEFAULT `'ticket_status.open'::text` | master.lookup_value(lookup_key) | NO ACTION | — | ticket_status.open | Foreign key linking `ticket status key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `support` | `support_ticket` | `priority_key` | `TEXT` | NO | 'support_priority.normal'::text | FK, DEFAULT `'support_priority.normal'::text` | master.lookup_value(lookup_key) | NO ACTION | — | support_priority.normal | Foreign key linking `priority key` to `master.lookup_value(lookup_key)`. | `Internal` |
| `support` | `support_ticket` | `assigned_to_user_id` | `UUID` | YES | — | FK | identity.user_account(id) | NO ACTION | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `assigned to user id` to `identity.user_account(id)`. | `Internal` |
| `support` | `support_ticket` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `support` | `support_ticket` | `updated_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was last modified. | `Internal` |
| `support` | `support_ticket` | `resolved_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when resolved occurred. | `Internal` |

---

## Schema `community`

Community forums, posts, reactions, and peer engagement.

### `community.community_post` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((visibility_code)::text = ANY ((ARRAY['public'::character varying, 'tenant'::character varying, 'private'::character varying])::text[]))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `community` | `community_post` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `community.community_post`. | `Internal` |
| `community` | `community_post` | `author_user_id` | `UUID` | NO | — | FK | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `author user id` to `identity.user_account(id)`. | `Internal` |
| `community` | `community_post` | `tenant_id` | `UUID` | YES | — | FK | tenant.tenant(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Owning tenant workspace identifier for multi-tenant isolation and RLS scoping. | `Internal` |
| `community` | `community_post` | `language_code` | `VARCHAR(15)` | NO | 'en'::character varying | DEFAULT `'en'::character varying` | — | — | — | en | Stores language code for `community post`. | `Internal` |
| `community` | `community_post` | `body` | `TEXT` | NO | — | — | — | — | — | What helped you prepare for your first backend engineering interview? | Stores body for `community post`. | `Internal` |
| `community` | `community_post` | `visibility_code` | `VARCHAR(30)` | NO | 'public'::character varying | DEFAULT `'public'::character varying` | — | — | ((visibility_code)::text = ANY ((ARRAY['public'::character varying, 'tenant'::character varying, 'private'::character varying])::text[])) | CSE | Stores visibility code for `community post`. | `Internal` |
| `community` | `community_post` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |
| `community` | `community_post` | `edited_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when edited occurred. | `Internal` |
| `community` | `community_post` | `removed_at` | `TIMESTAMPTZ` | YES | — | — | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when removed occurred. | `Internal` |

### `community.community_reaction` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (1):** `((reaction_code)::text = ANY ((ARRAY['like'::character varying, 'helpful'::character varying, 'celebrate'::character varying, 'insightful'::character varying])::text[]))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `community` | `community_reaction` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `community.community_reaction`. | `Internal` |
| `community` | `community_reaction` | `post_id` | `UUID` | NO | — | FK, UNIQUE (post_id, user_account_id, reaction_code) | community.community_post(id) | CASCADE | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `post id` to `community.community_post(id)`. | `Internal` |
| `community` | `community_reaction` | `user_account_id` | `UUID` | NO | — | FK, UNIQUE (post_id, user_account_id, reaction_code) | identity.user_account(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the global person/user account in `identity.user_account`. | `Personal` |
| `community` | `community_reaction` | `reaction_code` | `VARCHAR(30)` | NO | — | UNIQUE (post_id, user_account_id, reaction_code) | — | — | ((reaction_code)::text = ANY ((ARRAY['like'::character varying, 'helpful'::character varying, 'celebrate'::character varying, 'insightful'::character varying])::text[])) | CSE | Stores reaction code for `community reaction`. | `Internal` |
| `community` | `community_reaction` | `created_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp when the record was first created. | `Internal` |

---

## Schema `learning`

Learning courses, enrollments, assessments, and micro-credentials.

### `learning.course_catalog` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `learning` | `course_catalog` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `learning.course_catalog`. | `Internal` |
| `learning` | `course_catalog` | `provider_code` | `VARCHAR(80)` | YES | — | UNIQUE (provider_code, external_course_id) | — | — | — | CSE | Stores provider code for `course catalog`. | `Internal` |
| `learning` | `course_catalog` | `external_course_id` | `VARCHAR(180)` | YES | — | UNIQUE (provider_code, external_course_id) | — | — | — | 00000000-0000-4000-8000-000000000101 | Stores external course id for `course catalog`. | `Internal` |
| `learning` | `course_catalog` | `course_name` | `VARCHAR(220)` | NO | — | — | — | — | — | Foundations of PostgreSQL for Application Developers | Stores course name for `course catalog`. | `Internal` |
| `learning` | `course_catalog` | `course_url` | `VARCHAR(500)` | YES | — | — | — | — | — | https://learning.example.invalid/postgresql-foundations | Stores course url for `course catalog`. | `Internal` |
| `learning` | `course_catalog` | `language_code` | `VARCHAR(15)` | NO | 'en'::character varying | DEFAULT `'en'::character varying` | — | — | — | en | Stores language code for `course catalog`. | `Internal` |
| `learning` | `course_catalog` | `skill_id` | `UUID` | YES | — | FK | master.skill(id) | SET NULL | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `skill id` to `master.skill(id)`. | `Internal` |
| `learning` | `course_catalog` | `is_active` | `BOOLEAN` | NO | true | DEFAULT `true` | — | — | — | true | Boolean flag indicating whether this record is currently active for selection. | `Internal` |

### `learning.course_enrolment` (BASE TABLE)

- **Security:** RLS: Enabled
- **Table Checks (2):** `((enrolment_status)::text = ANY ((ARRAY['enrolled'::character varying, 'in_progress'::character varying, 'completed'::character varying, 'withdrawn'::character varying])::text[]))`; `((completed_at IS NULL) OR (completed_at >= enrolled_at))`

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `learning` | `course_enrolment` | `id` | `UUID` | NO | gen_random_uuid() | PK, DEFAULT `gen_random_uuid()` | — | — | — | 00000000-0000-4000-8000-000000000001 | Surrogate `UUID` primary key for `learning.course_enrolment`. | `Internal` |
| `learning` | `course_enrolment` | `candidate_profile_id` | `UUID` | NO | — | FK, UNIQUE (candidate_profile_id, course_id) | profile.candidate_profile(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Reference to the person-owned canonical candidate profile in `profile.candidate_profile`. | `Personal` |
| `learning` | `course_enrolment` | `course_id` | `UUID` | NO | — | FK, UNIQUE (candidate_profile_id, course_id) | learning.course_catalog(id) | RESTRICT | — | 00000000-0000-4000-8000-000000000001 | Foreign key linking `course id` to `learning.course_catalog(id)`. | `Internal` |
| `learning` | `course_enrolment` | `enrolment_status` | `VARCHAR(40)` | NO | — | — | — | — | ((enrolment_status)::text = ANY ((ARRAY['enrolled'::character varying, 'in_progress'::character varying, 'completed'::character varying, 'withdrawn'::character varying])::text[])) | in_progress | Stores enrolment status for `course enrolment`. | `Internal` |
| `learning` | `course_enrolment` | `enrolled_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | ((completed_at IS NULL) OR (completed_at >= enrolled_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when enrolled occurred. | `Internal` |
| `learning` | `course_enrolment` | `completed_at` | `TIMESTAMPTZ` | YES | — | — | — | — | ((completed_at IS NULL) OR (completed_at >= enrolled_at)) | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when completed occurred. | `Internal` |
| `learning` | `course_enrolment` | `certificate_reference` | `VARCHAR(240)` | YES | — | — | — | — | — | CERT-SYNTH-2026-001 | Stores certificate reference for `course enrolment`. | `Internal` |

---

## Schema `public`

Migration ledger (tal_schema_migration) tracking applied immutable SQL versions and SHA-256 checksums.

### `public.tal_schema_migration` (BASE TABLE)

- **Security:** RLS: Disabled

| Schema | Table | Column | Data type | Nullable | Default | Key | References | On delete | Rule / check | Sample data | Description | Sensitivity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `public` | `tal_schema_migration` | `version` | `VARCHAR(20)` | NO | — | PK | — | — | — | V022 | Immutable migration version identifier (e.g., `V001`, `V019`). | `Internal` |
| `public` | `tal_schema_migration` | `file_name` | `TEXT` | NO | — | — | — | — | — | V022__campus_consent_and_cross_tenant_integrity.sql | Stores file name for `tal schema migration`. | `Internal` |
| `public` | `tal_schema_migration` | `checksum` | `CHAR(64)` | NO | — | — | — | — | — | 0430a5d39518ace40ff3872f7c3ca6e6cb01d78f947483714137c5ffb88ea34c | SHA-256 hex digest of the migration SQL file used to detect post-apply edits. | `Internal` |
| `public` | `tal_schema_migration` | `installed_at` | `TIMESTAMPTZ` | NO | now() | DEFAULT `now()` | — | — | — | 2026-06-15 09:00:00+05:30 | UTC timestamp recording when installed occurred. | `Internal` |
