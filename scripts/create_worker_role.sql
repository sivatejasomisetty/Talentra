-- Separate background integration/notification worker role. Keep its credential separate from the API role.
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='talentra_worker') THEN
  EXECUTE 'CREATE ROLE talentra_worker LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOBYPASSRLS';
 END IF;
END $$;
DO $$ BEGIN EXECUTE format('GRANT CONNECT ON DATABASE %I TO talentra_worker',current_database()); END $$;
GRANT USAGE ON SCHEMA integration,communication TO talentra_worker;
GRANT SELECT,UPDATE ON integration.outbox_event,integration.inbox_event,communication.notification_delivery TO talentra_worker;
GRANT USAGE,SELECT ON SEQUENCE integration.outbox_event_id_seq,integration.inbox_event_id_seq TO talentra_worker;
-- Worker is a private server process; do not expose this role or its password to frontend code.
