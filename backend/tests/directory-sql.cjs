// TC-DIRECTORY. Execute the V031 SELECT bodies with inline relations and
// context values. The separate rollback test verifies ownership, RLS and grants.
const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const { join } = require("node:path");
const { PGlite } = require("@electric-sql/pglite");

const ddl = readFileSync(
  join(__dirname, "../../migrations/V031__personal_workspace_directory.sql"),
  "utf8",
);
function body(name) {
  const parts = ddl.split("$" + name + "$");
  assert.equal(parts.length, 3);
  return parts[1];
}
// Correlate function arguments without creating any schema objects.
const role = body("role").replace(
  "security.is_tenant_member(p_tenant_id,p_user_id)",
  "(" + body("member") + ")",
);
const directory = body("directory")
  .replace(
    "security.has_tenant_role(m.tenant_id,p_role,m.user_account_id)",
    "EXISTS (SELECT 1 FROM LATERAL (SELECT m.tenant_id AS p_tenant_id, m.user_account_id AS p_user_id, p_role AS p_role_code) args WHERE (" +
      role +
      "))",
  )
  .replace("security.current_user_id()", "$1::int")
  .replace("security.current_tenant_id()", "$2::int")
  .replaceAll("p_role IN", "$3::text IN")
  .replaceAll("p_role<>", "$3::text<>")
  .replace("p_role AS p_role_code", "$3::text AS p_role_code")
  .replaceAll("tenant.tenant_membership", "members")
  .replaceAll("tenant.tenant_role_grant", "grants")
  .replaceAll("tenant.tenant", "workspaces")
  .replaceAll("identity.user_account", "accounts")
  .replaceAll("security.role_definition", "roles");

const sql =
  `
WITH cases AS (
 SELECT n, CASE n WHEN 3 THEN 2 WHEN 4 THEN 3 WHEN 5 THEN 4 ELSE 1 END AS actor
 FROM generate_series(1,18) n
), workspaces AS (
 SELECT n AS id,'Nila' AS tenant_name,
  CASE WHEN n=6 THEN 'inactive' ELSE 'tenant_status.active' END AS tenant_status_key,
  CASE WHEN n=7 THEN now() END AS deleted_at,
  CASE WHEN n=17 THEN 'tenant_type.university' ELSE 'tenant_type.employer' END AS tenant_type_key
 FROM cases
), accounts AS (
 SELECT n AS id, CASE WHEN n=3 THEN 'inactive' ELSE 'account_status.active' END AS account_status_key,
  CASE WHEN n=4 THEN now() END AS deleted_at FROM generate_series(1,4) n
), members AS (
 SELECT n AS tenant_id,actor AS user_account_id,
  CASE WHEN n=8 THEN 'inactive' ELSE 'membership_status.active' END AS membership_status_key,
  CASE WHEN n=9 THEN now()+interval '1 second' ELSE now() END AS joined_at,
  CASE WHEN n=10 THEN now() END AS ended_at
 FROM cases
), grants AS (
 SELECT n AS tenant_id,actor AS user_account_id,n AS role_definition_id,
  CASE WHEN n=11 THEN now()+interval '1 second' ELSE now() END AS granted_at,
  CASE WHEN n=12 THEN now() END AS revoked_at
 FROM cases WHERE n<>13
), roles AS (
 SELECT n AS id, n<>14 AS is_active, CASE WHEN n=15 THEN 'platform_admin'
  WHEN n in (16,17) THEN 'placement_officer' WHEN n=18 THEN 'billing_admin'
  ELSE 'recruiter' END AS role_code FROM cases
)
` + directory;

async function main() {
  const db = new PGlite();
  try {
    await db.exec("BEGIN READ ONLY");
    for (const [actor, tenant, view, expected] of [
      [1, null, "recruiter", [1, 2]],
      [2, null, "recruiter", [3]],
      [3, null, "recruiter", []],
      [4, null, "recruiter", []],
      [null, null, "recruiter", []],
      [1, 1, "recruiter", []],
      [1, null, "placement_officer", [17]],
      [1, null, "billing_admin", [18]],
      [1, null, "platform_admin", []],
      [1, null, "candidate", []],
    ]) {
      const result = await db.query(sql, [actor, tenant, view]);
      assert.deepEqual(
        result.rows,
        expected.map((id) => ({ id, tenant_name: "Nila" })),
      );
    }
    await db.exec("ROLLBACK");
    console.log(
      "V031 directory predicates passed 10 lookups over 18 membership cases.",
    );
  } finally {
    await db.close();
  }
}
main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
