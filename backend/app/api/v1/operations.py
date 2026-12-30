"""Administrative read models. No impersonation or elevated sessions."""
from fastapi import APIRouter
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.auth.dependencies import STAFF_SESSION
from app.core.exceptions import AuthorizationError
from .hiring import rows

router = APIRouter(tags=["operations"])

# Collapse partial refunds before summing orders. Never let a larger order
# mask another order's excess refund, even within the same currency.
COLLECTIONS = """
    WITH orders AS (
        SELECT p.id,p.currency_code,p.amount,p.payment_status_key='payment_status.succeeded' AS paid,
            coalesce(sum(r.amount),0) AS refunded,
            bool_or(r.currency_code<>p.currency_code OR r.created_at<p.created_at
                    OR r.created_at>now()) OR p.created_at>now()
                OR count(r.provider_ref)<>count(DISTINCT r.provider_ref) AS invalid
        FROM billing.payment_order p
        LEFT JOIN billing.refund r ON r.payment_order_id=p.id
            AND r.refund_status_key='refund_status.processed'
        WHERE p.tenant_id=security.current_tenant_id()
        GROUP BY p.id,p.currency_code,p.amount,p.payment_status_key,p.created_at
    )
    SELECT currency_code,coalesce(sum(amount) FILTER (WHERE paid),0)::text AS gross,
        sum(refunded)::text AS refunded,
        count(*) FILTER (WHERE invalid OR refunded>amount OR (NOT paid AND refunded>0)) AS conflicts
    FROM orders GROUP BY currency_code ORDER BY currency_code
"""


@router.get("/billing")
def billing(session: Session = STAFF_SESSION):
    if not session.execute(text("""
        SELECT security.has_tenant_role(security.current_tenant_id(),'billing_admin')
            OR security.has_tenant_role(security.current_tenant_id(),'tenant_admin')
    """)).scalar_one():
        raise AuthorizationError("Workspace billing access required")
    # Keep exact decimal strings, separate currencies and distinct business events.
    return {
        "as_of": session.execute(text("SELECT now()")).scalar_one(),
        "wallets": rows(session, """
            SELECT w.currency_code,split_part(w.wallet_status_key,'.',2) AS status,
                w.available_balance::text AS balance,
                coalesce(sum(e.amount),0)::text AS ledger_total,
                (w.available_balance=coalesce(sum(e.amount),0)
                    AND count(*) FILTER(WHERE e.currency_code<>w.currency_code)=0) AS reconciled,
                count(e.id) AS entries
            FROM billing.wallet w
            LEFT JOIN billing.wallet_ledger_entry e ON e.wallet_id=w.id
            WHERE w.tenant_id=security.current_tenant_id()
            GROUP BY w.id ORDER BY w.currency_code
        """, {}),
        "activity": rows(session, """
            WITH events AS (
                SELECT 'Invoices' AS kind,i.currency_code,
                    CASE WHEN i.invoice_status_key='invoice_status.issued' AND i.due_at<now()
                        THEN 'overdue' ELSE split_part(i.invoice_status_key,'.',2) END AS status,
                    i.total_amount AS amount
                FROM billing.invoice i WHERE i.tenant_id=security.current_tenant_id()
                UNION ALL
                SELECT 'Payment orders',p.currency_code,split_part(p.payment_status_key,'.',2),p.amount
                FROM billing.payment_order p WHERE p.tenant_id=security.current_tenant_id()
                UNION ALL
                SELECT 'Refunds',r.currency_code,split_part(r.refund_status_key,'.',2),r.amount
                FROM billing.refund r JOIN billing.payment_order p ON p.id=r.payment_order_id
                WHERE p.tenant_id=security.current_tenant_id()
            )
            SELECT kind,currency_code,status,count(*) AS records,sum(amount)::text AS total
            FROM events GROUP BY kind,currency_code,status ORDER BY currency_code,kind,status
        """, {}),
        "collections": rows(session, COLLECTIONS, {}),
        "licences": rows(session, """
            SELECT l.id,p.plan_name,split_part(l.licence_status_key,'.',2) AS status,
                l.maximum_users,l.maximum_devices_per_user,
                (SELECT count(*) FROM licensing.seat_allocation a
                 WHERE (a.licence_id,a.tenant_id)=(l.id,l.tenant_id) AND a.allocated_at<=now()
                   AND (a.released_at IS NULL OR a.released_at>now())) AS occupied,
                (SELECT s.period_end FROM licensing.subscription_period s WHERE s.licence_id=l.id
                  AND s.period_status_key='subscription_period_status.active'
                  AND s.period_start<=now() AND now()<s.period_end) AS period_end
            FROM licensing.licence l JOIN billing.subscription_plan p ON p.id=l.plan_id
            WHERE l.tenant_id=security.current_tenant_id() ORDER BY p.plan_name,l.id
        """, {}),
    }


@router.get("/platform/checks")
def platform_checks(session: Session = STAFF_SESSION):
    if not session.execute(text("SELECT security.is_platform_admin()")).scalar_one():
        raise AuthorizationError("Platform administrator required")
    # Inspect the connection actually serving this request. Do not open break-glass
    # access or select customer records to generate this view.
    runtime = session.execute(text("""
        SELECT now() AS as_of, NOT rolsuper AND NOT rolbypassrls AS restricted,
               current_setting('transaction_read_only')='on' AS read_only,
               current_setting('transaction_isolation')='repeatable read' AS consistent,
               NOT security.platform_access_active() AS ordinary_access
        FROM pg_roles WHERE rolname=current_user
    """)).mappings().one()
    checks = rows(session, """
        WITH scope(relation,append_only) AS (VALUES
          ('profile.candidate_profile',false),('recruitment.job_requirement',false),
          ('recruitment.application',false),('recruitment.application_status_event',true),
          ('sourcing.consultant_engagement',false),('gig.gig_assignment',false),
          ('billing.wallet',false),('billing.wallet_ledger_entry',true),
          ('licensing.licence',false),('security.audit_event',true)
        )
        SELECT s.relation,c.oid IS NOT NULL AS present,
               row_security_active(c.oid) AS rls_active,
               NOT pg_has_role(c.relowner,'USAGE') AS independent_owner,
               CASE WHEN s.append_only THEN NOT (
                    has_any_column_privilege(c.oid,'UPDATE')
                    OR has_table_privilege(c.oid,'DELETE,TRUNCATE')) END AS protected_history
        FROM scope s LEFT JOIN pg_class c ON c.oid=to_regclass(s.relation)
        ORDER BY s.relation
    """, {})
    return {**runtime, "tables": checks}
