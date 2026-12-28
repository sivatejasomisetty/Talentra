-- TC-DIRECTORY. Disposable V031 demo only. Revoke and repeat as the same actor.
BEGIN;
SET LOCAL ROLE talentra_app;
DO $$
BEGIN
 IF EXISTS (SELECT FROM security.my_workspaces('recruiter')) THEN
  RAISE EXCEPTION 'Directory without identity';
 END IF;
 PERFORM security.set_request_context('00000000-0000-4000-8000-000000000005', NULL);
 IF current_user <> 'talentra_app' OR NOT row_security_active('tenant.tenant_membership')
    OR EXISTS (SELECT FROM tenant.tenant)
    OR (SELECT count(*) FROM security.my_workspaces('recruiter')) <> 1
    OR NOT EXISTS (SELECT FROM security.my_workspaces('recruiter')
        WHERE id='00000000-0000-4000-8000-000000000102' AND tenant_name='Nila Analytics')
    OR EXISTS (SELECT FROM security.my_workspaces('tenant_admin'))
    OR EXISTS (SELECT FROM security.my_workspaces('platform_admin'))
 THEN RAISE EXCEPTION 'Recruiter directory or ordinary RLS failed'; END IF;
 PERFORM security.set_request_context('00000000-0000-4000-8000-000000000007', NULL);
 IF EXISTS (SELECT FROM security.my_workspaces('recruiter')) THEN
  RAISE EXCEPTION 'Candidate received recruiter memberships';
 END IF;
 PERFORM security.set_request_context('00000000-0000-4000-8000-000000000005',
                                     '00000000-0000-4000-8000-000000000102');
 IF EXISTS (SELECT FROM security.my_workspaces('recruiter')) THEN
  RAISE EXCEPTION 'Tenant-scoped request received directory';
 END IF;
 PERFORM security.set_request_context('00000000-0000-4000-8000-000000000005', NULL);
END $$;
RESET ROLE;
SAVEPOINT active_membership;
-- The display name is not an identifier. Another workspace with the same
-- name must be returned only after its own grant takes effect.
INSERT INTO tenant.tenant(id,tenant_code,tenant_name,tenant_type_key)
SELECT '00000000-0000-4000-8000-000000000192','QA-DIRECTORY',tenant_name,tenant_type_key
FROM tenant.tenant WHERE id='00000000-0000-4000-8000-000000000102';
INSERT INTO tenant.tenant_membership(tenant_id,user_account_id)
VALUES ('00000000-0000-4000-8000-000000000192','00000000-0000-4000-8000-000000000005');
INSERT INTO tenant.tenant_role_grant(tenant_id,user_account_id,role_definition_id,granted_at)
SELECT '00000000-0000-4000-8000-000000000192','00000000-0000-4000-8000-000000000005',
       id,now()+interval '1 day' FROM security.role_definition WHERE role_code='recruiter';
SET LOCAL ROLE talentra_app;
DO $$ BEGIN
 IF (SELECT count(*) FROM security.my_workspaces('recruiter'))<>1
 OR security.has_tenant_role('00000000-0000-4000-8000-000000000192','recruiter')
 THEN RAISE EXCEPTION 'Future role became effective early'; END IF;
END $$;
RESET ROLE;
UPDATE tenant.tenant_role_grant SET granted_at=now()
 WHERE tenant_id='00000000-0000-4000-8000-000000000192';
SET LOCAL ROLE talentra_app;
DO $$ BEGIN
 IF (SELECT count(DISTINCT id) FROM security.my_workspaces('recruiter')
     WHERE tenant_name='Nila Analytics')<>2 OR EXISTS (SELECT FROM tenant.tenant)
 THEN RAISE EXCEPTION 'Same-name workspaces or tenant isolation failed'; END IF;
END $$;
ROLLBACK TO active_membership;
UPDATE security.role_definition SET is_active=false WHERE role_code='recruiter';
SET LOCAL ROLE talentra_app;
DO $$ BEGIN
 IF EXISTS (SELECT FROM security.my_workspaces('recruiter'))
 OR security.has_tenant_role('00000000-0000-4000-8000-000000000102','recruiter')
 THEN RAISE EXCEPTION 'Inactive role still effective'; END IF;
END $$;
ROLLBACK TO active_membership;
UPDATE tenant.tenant_role_grant SET revoked_at=now()
 WHERE tenant_id='00000000-0000-4000-8000-000000000102'
 AND user_account_id='00000000-0000-4000-8000-000000000005' AND revoked_at IS NULL;
SET LOCAL ROLE talentra_app;
DO $$ BEGIN
 IF EXISTS (SELECT FROM security.my_workspaces('recruiter'))
 OR security.has_tenant_role('00000000-0000-4000-8000-000000000102','recruiter')
 THEN RAISE EXCEPTION 'Role revocation ignored'; END IF;
END $$;
ROLLBACK TO active_membership;
UPDATE tenant.tenant_membership SET ended_at=now()
 WHERE tenant_id='00000000-0000-4000-8000-000000000102'
 AND user_account_id='00000000-0000-4000-8000-000000000005';
SET LOCAL ROLE talentra_app;
DO $$ BEGIN
 IF EXISTS (SELECT FROM security.my_workspaces('recruiter'))
 OR security.is_tenant_member('00000000-0000-4000-8000-000000000102')
 OR security.has_tenant_role('00000000-0000-4000-8000-000000000102','recruiter')
 THEN RAISE EXCEPTION 'Ended membership still visible'; END IF;
END $$;
ROLLBACK TO active_membership;
UPDATE tenant.tenant SET deleted_at=now() WHERE id='00000000-0000-4000-8000-000000000102';
SET LOCAL ROLE talentra_app;
DO $$ BEGIN
 IF EXISTS (SELECT FROM security.my_workspaces('recruiter'))
 OR security.is_tenant_member('00000000-0000-4000-8000-000000000102')
 THEN RAISE EXCEPTION 'Deleted tenant still visible'; END IF;
END $$;
ROLLBACK;
