-- Harden security.audit_event with forced row-level security.
-- Prevents cross-tenant audit reads and forged actor/tenant inserts while preserving
-- platform break-glass auditability and immutability.

ALTER TABLE security.audit_event ENABLE ROW LEVEL SECURITY;
ALTER TABLE security.audit_event FORCE ROW LEVEL SECURITY;

-- Tenant-scoped read: only tenant_admin or employer_admin of the matching active tenant.
CREATE POLICY audit_event_tenant_read ON security.audit_event FOR SELECT
 USING (
   tenant_id IS NOT NULL
   AND tenant_id = security.current_tenant_id()
   AND security.is_tenant_member(tenant_id)
   AND (
     security.has_tenant_role(tenant_id, 'tenant_admin')
     OR security.has_tenant_role(tenant_id, 'employer_admin')
   )
 );

-- Platform-level read: only during an active, reasoned break-glass session.
CREATE POLICY audit_event_platform_read ON security.audit_event FOR SELECT
 USING (security.platform_access_active());

-- Context-bound insert: actor must match current_user_id(); tenant_id must match current_tenant_id(),
-- or be NULL only when the authenticated actor is a platform_admin (e.g. break-glass session audit).
CREATE POLICY audit_event_context_insert ON security.audit_event FOR INSERT
 WITH CHECK (
   security.current_user_id() IS NOT NULL
   AND actor_user_id = security.current_user_id()
   AND (
     (tenant_id IS NOT NULL AND tenant_id = security.current_tenant_id())
     OR (tenant_id IS NULL AND security.is_platform_admin(security.current_user_id()))
   )
 );
