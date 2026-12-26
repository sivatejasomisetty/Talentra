-- Operator-only whole-fixture counts. Boolean flags and amounts never cross workspaces in the API.
WITH seats AS (
 SELECT l.id,l.maximum_users,count(s.id) AS used
 FROM licensing.licence l LEFT JOIN licensing.seat_allocation s
 ON (s.tenant_id,s.licence_id)=(l.tenant_id,l.id) AND s.released_at IS NULL
 WHERE l.licence_status_key='licence_status.active'
 GROUP BY l.id
)
SELECT json_build_object(
 'Reference values',(SELECT count(*) FROM master.lookup_value),
 'User accounts',(SELECT count(*) FROM identity.user_account),
 'Organisations',(SELECT count(*) FROM organisation.organisation),
 'Gig requests',(SELECT count(*) FROM gig.gig_request),
 'Gig applications',(SELECT count(*) FROM gig.gig_application),
 'Gig assignments',(SELECT count(*) FROM gig.gig_assignment),
 'Capacity breaches',(SELECT count(*) FROM gig.gig_request WHERE accepted_count>capacity),
 'Sourcing requests',(SELECT count(*) FROM sourcing.sourcing_request),
 'Accepted engagements',(SELECT count(*) FROM sourcing.consultant_engagement
   WHERE engagement_status_key='engagement_status.accepted' AND accepted_at IS NOT NULL),
 'Active licences',(SELECT count(*) FROM seats),
 'Seats allocated',(SELECT coalesce(sum(used),0) FROM seats),
 'Seat limit',(SELECT coalesce(sum(maximum_users),0) FROM seats),
 'Overallocated licences',(SELECT count(*) FROM seats WHERE used>maximum_users),
 'Payment attempts',(SELECT count(*) FROM billing.payment_order),
 'Successful payments',(SELECT count(*) FROM billing.payment_order WHERE payment_status_key='payment_status.succeeded'),
 'Processed refunds',(SELECT count(*) FROM billing.refund WHERE refund_status_key='refund_status.processed'),
 'Notifications',(SELECT count(*) FROM communication.notification_delivery),
 'Delivered',(SELECT count(*) FROM communication.notification_delivery WHERE delivery_status_key='notification_delivery_status.delivered'),
 'Community posts',(SELECT count(*) FROM community.community_post),
 'Consent records',(SELECT count(*) FROM identity.consent_record),
 'Audit events',(SELECT count(*) FROM security.audit_event),
 'Application facts',(SELECT count(*) FROM analytics.fact_application),
 'Reserved identifiers',(SELECT count(*) FROM information_schema.columns c
    JOIN pg_get_keywords() k ON k.word IN (lower(c.table_name),lower(c.column_name))
    WHERE k.catcode='R' AND c.table_schema NOT IN ('information_schema','pg_catalog'))
);
