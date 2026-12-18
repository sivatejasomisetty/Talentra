CREATE TABLE communication.notification_preference (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    notification_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key), channel_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    is_enabled boolean NOT NULL DEFAULT true, updated_at timestamptz NOT NULL DEFAULT now(), UNIQUE(user_account_id,notification_type_key,channel_key)
);
CREATE TABLE communication.notification_delivery (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_account_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    notification_type_key text NOT NULL REFERENCES master.lookup_value(lookup_key), channel_key text NOT NULL REFERENCES master.lookup_value(lookup_key),
    delivery_status_key text NOT NULL DEFAULT 'notification_delivery_status.queued' REFERENCES master.lookup_value(lookup_key),
    provider_code varchar(80), provider_message_ref varchar(180), template_key varchar(120),
    payload_metadata jsonb NOT NULL DEFAULT '{}'::jsonb, queued_at timestamptz NOT NULL DEFAULT now(), sent_at timestamptz, delivered_at timestamptz,
    failed_at timestamptz, failure_code varchar(120), retain_until timestamptz
);
CREATE INDEX idx_notification_delivery_user_time ON communication.notification_delivery(user_account_id,queued_at DESC);
CREATE INDEX idx_notification_delivery_queue ON communication.notification_delivery(delivery_status_key,queued_at) WHERE delivery_status_key IN ('notification_delivery_status.queued');

CREATE TABLE integration.outbox_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, aggregate_type varchar(100) NOT NULL, aggregate_id varchar(180) NOT NULL,
    event_type varchar(120) NOT NULL, idempotency_key varchar(180) NOT NULL UNIQUE, payload jsonb NOT NULL,
    outbox_status_key text NOT NULL DEFAULT 'outbox_status.pending' REFERENCES master.lookup_value(lookup_key),
    created_at timestamptz NOT NULL DEFAULT now(), available_at timestamptz NOT NULL DEFAULT now(),
    attempt_count integer NOT NULL DEFAULT 0 CHECK(attempt_count >= 0), locked_at timestamptz, processed_at timestamptz, last_error varchar(1000)
);
CREATE INDEX idx_outbox_poll ON integration.outbox_event(outbox_status_key,available_at,id) WHERE outbox_status_key IN ('outbox_status.pending','outbox_status.retry');
CREATE TABLE integration.inbox_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, provider_code varchar(80) NOT NULL, provider_event_id varchar(180) NOT NULL,
    event_type varchar(120) NOT NULL, payload_hash char(64) NOT NULL, payload jsonb NOT NULL,
    inbox_status_key text NOT NULL DEFAULT 'inbox_status.received' REFERENCES master.lookup_value(lookup_key),
    received_at timestamptz NOT NULL DEFAULT now(), processed_at timestamptz, last_error varchar(1000),
    UNIQUE(provider_code,provider_event_id)
);
CREATE INDEX idx_inbox_status_time ON integration.inbox_event(inbox_status_key,received_at);

CREATE TABLE support.support_ticket (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid REFERENCES tenant.tenant(id) ON DELETE RESTRICT,
    requester_user_id uuid NOT NULL REFERENCES identity.user_account(id) ON DELETE RESTRICT,
    subject varchar(200) NOT NULL, description text NOT NULL,
    ticket_status_key text NOT NULL DEFAULT 'ticket_status.open' REFERENCES master.lookup_value(lookup_key),
    priority_key text NOT NULL DEFAULT 'support_priority.normal' REFERENCES master.lookup_value(lookup_key),
    assigned_to_user_id uuid REFERENCES identity.user_account(id), created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), resolved_at timestamptz
);
CREATE INDEX idx_support_ticket_tenant_status ON support.support_ticket(tenant_id,ticket_status_key,created_at DESC);
CREATE TABLE support.faq_article (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), article_key varchar(120) NOT NULL UNIQUE, language_code varchar(15) NOT NULL DEFAULT 'en',
    title varchar(240) NOT NULL, body_markdown text NOT NULL, is_published boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);

-- Security-invoker views ensure underlying table privileges and RLS remain relevant for the querying role (PostgreSQL 15+).
CREATE VIEW analytics.v_application_pipeline WITH (security_invoker=true) AS
SELECT a.tenant_id, a.job_requirement_id, j.title, a.application_status_key, count(*) AS application_count,
       min(a.submitted_at) AS first_application_at, max(a.submitted_at) AS latest_application_at
FROM recruitment.application a JOIN recruitment.job_requirement j ON j.id=a.job_requirement_id
GROUP BY a.tenant_id,a.job_requirement_id,j.title,a.application_status_key;
CREATE VIEW analytics.v_job_funnel WITH (security_invoker=true) AS
SELECT tenant_id, job_requirement_id,
       count(*) AS total_applications,
       count(*) FILTER(WHERE application_status_key='application_status.shortlisted') AS shortlisted,
       count(*) FILTER(WHERE application_status_key='application_status.interview') AS interviews,
       count(*) FILTER(WHERE application_status_key='application_status.offered') AS offers,
       count(*) FILTER(WHERE application_status_key='application_status.joined') AS joined
FROM recruitment.application GROUP BY tenant_id,job_requirement_id;
CREATE VIEW analytics.v_gig_request_capacity WITH (security_invoker=true) AS
SELECT tenant_id,id AS gig_request_id,title,capacity,accepted_count,(capacity-accepted_count) AS remaining_capacity,
       request_status_key,start_at,end_at FROM gig.gig_request;
