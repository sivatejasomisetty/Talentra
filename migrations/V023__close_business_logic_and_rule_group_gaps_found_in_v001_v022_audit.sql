-- V023: Close business-logic and rule-group gaps found in the V001-V022 audit.

-- 1) Attach missing set_updated_at() trigger to communication.notification_preference
DROP TRIGGER IF EXISTS trg_notification_preference_set_updated_at ON communication.notification_preference;
CREATE TRIGGER trg_notification_preference_set_updated_at
    BEFORE UPDATE ON communication.notification_preference
    FOR EACH ROW EXECUTE FUNCTION security.set_updated_at();

-- 2) Fix NULL-duplicate uniqueness in market tables (PostgreSQL 15+)
ALTER TABLE market.salary_benchmark
    DROP CONSTRAINT IF EXISTS uq_salary_benchmark_dim,
    ADD CONSTRAINT uq_salary_benchmark_dim
        UNIQUE NULLS NOT DISTINCT (role_title, country_code, city, experience_band, currency_code, period_label);

ALTER TABLE market.trending_snapshot
    DROP CONSTRAINT IF EXISTS uq_trending_snapshot_dim,
    ADD CONSTRAINT uq_trending_snapshot_dim
        UNIQUE NULLS NOT DISTINCT (snapshot_date, entity_type, entity_key, country_code);

-- 3) Enforce append-only immutability on ledger & audit tables
CREATE OR REPLACE FUNCTION security.reject_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    RAISE EXCEPTION '% on %.% is forbidden (append-only table)', TG_OP, TG_TABLE_SCHEMA, TG_TABLE_NAME
        USING ERRCODE = 'restrict_violation';
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_event_immutable ON security.audit_event;
CREATE TRIGGER trg_audit_event_immutable
    BEFORE UPDATE OR DELETE ON security.audit_event
    FOR EACH ROW EXECUTE FUNCTION security.reject_mutation();

DROP TRIGGER IF EXISTS trg_wallet_ledger_immutable ON billing.wallet_ledger_entry;
CREATE TRIGGER trg_wallet_ledger_immutable
    BEFORE UPDATE OR DELETE ON billing.wallet_ledger_entry
    FOR EACH ROW EXECUTE FUNCTION security.reject_mutation();

DROP TRIGGER IF EXISTS trg_app_status_event_immutable ON recruitment.application_status_event;
CREATE TRIGGER trg_app_status_event_immutable
    BEFORE UPDATE OR DELETE ON recruitment.application_status_event
    FOR EACH ROW EXECUTE FUNCTION security.reject_mutation();

-- 4) Enforce gig_rating only after gig_assignment is completed
CREATE OR REPLACE FUNCTION gig.validate_gig_rating()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, gig
AS $$
DECLARE
    v_status text;
BEGIN
    SELECT assignment_status_key INTO v_status
    FROM gig.gig_assignment
    WHERE id = NEW.gig_assignment_id;

    IF v_status IS DISTINCT FROM 'gig_assignment_status.completed' THEN
        RAISE EXCEPTION 'Cannot rate a gig assignment until it is completed (current status: %)', v_status
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_gig_rating_validate ON gig.gig_rating;
CREATE TRIGGER trg_gig_rating_validate
    BEFORE INSERT ON gig.gig_rating
    FOR EACH ROW EXECUTE FUNCTION gig.validate_gig_rating();

-- 5) Validate placement_eligibility cutoff rules when status is 'eligible'
CREATE OR REPLACE FUNCTION campus.validate_placement_eligibility_cutoff()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, campus
AS $$
DECLARE
    v_min_cgpa numeric(4,2);
    v_max_backlogs smallint;
BEGIN
    IF NEW.eligibility_status = 'eligible' THEN
        SELECT min_cgpa, max_active_backlogs
          INTO v_min_cgpa, v_max_backlogs
        FROM campus.placement_drive
        WHERE id = NEW.placement_drive_id AND tenant_id = NEW.tenant_id;

        IF v_min_cgpa IS NOT NULL AND (NEW.cgpa IS NULL OR NEW.cgpa < v_min_cgpa) THEN
            RAISE EXCEPTION 'Candidate CGPA (%) does not meet drive minimum (%)', NEW.cgpa, v_min_cgpa
                USING ERRCODE = 'check_violation';
        END IF;

        IF v_max_backlogs IS NOT NULL AND NEW.active_backlogs > v_max_backlogs THEN
            RAISE EXCEPTION 'Candidate active backlogs (%) exceed drive maximum (%)', NEW.active_backlogs, v_max_backlogs
                USING ERRCODE = 'check_violation';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_placement_eligibility_cutoff ON campus.placement_eligibility;
CREATE TRIGGER trg_placement_eligibility_cutoff
    BEFORE INSERT OR UPDATE OF eligibility_status, cgpa, active_backlogs, placement_drive_id
    ON campus.placement_eligibility
    FOR EACH ROW EXECUTE FUNCTION campus.validate_placement_eligibility_cutoff();

-- 6) Add missing audit-actor FKs on V021 campus tables (matching V001-V006)
DO $$
DECLARE
    tbl text;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'academic_department',
        'academic_program',
        'academic_batch',
        'placement_drive',
        'placement_eligibility'
    ]
    LOOP
        EXECUTE format(
            'ALTER TABLE campus.%I
                ADD CONSTRAINT fk_%I_created_by FOREIGN KEY (created_by) REFERENCES identity.user_account(id) ON DELETE SET NULL,
                ADD CONSTRAINT fk_%I_updated_by FOREIGN KEY (updated_by) REFERENCES identity.user_account(id) ON DELETE SET NULL;',
            tbl, tbl, tbl
        );
    END LOOP;
END;
$$;

-- 7) Validate the V022 NOT VALID constraint once existing rows are clean
ALTER TABLE campus.placement_eligibility
    VALIDATE CONSTRAINT ck_placement_eligibility_authorization_required;