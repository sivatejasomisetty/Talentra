// Exercise the actual aggregate with inline PostgreSQL relations. RLS is a
// separate live QA check. No persistent database or identity is involved.
const assert = require("node:assert/strict");
const { execFileSync } = require("node:child_process");
const { PGlite } = require("@electric-sql/pglite");
const [query, personal] = JSON.parse(
  execFileSync(
    process.argv[2] || "python",
    [
      "-c",
      "import json; from app.api.v1.marketplace import OUTCOMES, PERSONAL; print(json.dumps([OUTCOMES, PERSONAL]))",
    ],
    { cwd: require("node:path").resolve(__dirname, ".."), encoding: "utf8" },
  ),
);

const fixture = `WITH apps AS (
  SELECT id, tenant_id, id AS gig_request_id, worker AS gig_worker_profile_id,
    'gig_application_status.'||status AS application_status_key, now()-age*interval '24 hours' AS applied_at
  FROM (VALUES (1,1,7,'accepted',10), (2,1,7,'rejected',2), (3,1,8,'applied',1),
    (4,1,8,'withdrawn',3), (5,1,7,'accepted',11), (6,2,7,'applied',1),
    (7,1,7,'applied',-1), (8,1,8,'accepted',2), (9,3,7,'accepted',2)
  ) f(id,tenant_id,worker,status,age)
), assignments AS (
  SELECT id, 1 AS tenant_id, id AS gig_application_id, id AS gig_request_id,
    worker AS gig_worker_profile_id, 'gig_assignment_status.'||status AS assignment_status_key, now() AS created_at
  FROM (VALUES (1,7,'cancelled'),(8,8,'assigned')) f(id,worker,status)
), workers(id,user_account_id,worker_status_key) AS (
  VALUES (7,70,'gig_worker_status.active'), (8,80,'gig_worker_status.active')
)`;

async function main() {
  const db = new PGlite();
  try {
    for (const [tenant, actor, expected] of [
      [1, null, [5, 2, 1, 1, 1, 1, 0]],
      [1, 70, [2, 1, 1, 0, 0, 1, 0]],
      [1, 80, [3, 1, 0, 1, 1, 0, 0]],
      [1, 99, [0, 0, 0, 0, 0, 0, 0]],
      [3, 70, [1, 0, 0, 0, 0, 0, 1]],
    ]) {
      const sql = (query + (actor ? personal : ""))
        .replaceAll(":days", "10")
        .replaceAll("security.current_tenant_id()", String(tenant))
        .replaceAll("security.current_user_id()", String(actor))
        .replace("gig.gig_application a", "apps a")
        .replace("gig.gig_assignment g", "assignments g")
        .replace("gig.gig_worker_profile w", "workers w");
      const {
        rows: [row],
      } = await db.query(fixture + sql);
      assert.deepEqual(
        [
          "applications",
          "accepted",
          "cancelled",
          "pending",
          "withdrawn",
          "rejected",
          "conflicts",
        ].map((key) => row[key]),
        expected,
      );
    }
    console.log("Gig outcomes passed five inline PostgreSQL cases.");
  } finally {
    await db.close();
  }
}
main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
