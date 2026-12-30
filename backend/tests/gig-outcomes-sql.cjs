// Exercise the actual aggregate with inline PostgreSQL relations. RLS is a
// separate live QA check. No persistent database or identity is involved.
const assert = require("node:assert/strict");
const { execFileSync } = require("node:child_process");
const { PGlite } = require("@electric-sql/pglite");
const [workspaceQuery, workerQuery] = JSON.parse(
  execFileSync(
    process.argv[2] || "python",
    [
      "-c",
      "import json; from app.api.v1.marketplace import outcomes_sql; print(json.dumps([outcomes_sql(personal=p) for p in (False, True)]))",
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
  SELECT id, tenant_id, id AS gig_application_id, CASE WHEN id IN (12,14) THEN 1 ELSE id END AS gig_request_id,
    worker AS gig_worker_profile_id, 'gig_assignment_status.'||status AS assignment_status_key,
    now()-(age+1)*interval '24 hours' AS created_at,
    now()-age*interval '24 hours'-interval '1 hour' AS start_at, now()-age*interval '24 hours' AS end_at
  FROM (VALUES (1,1,7,'cancelled',2),(8,1,8,'assigned',0),
    (10,1,7,'completed',10),(11,1,7,'completed',3),(12,1,8,'completed',1),
    (13,1,8,'in_progress',1),(14,1,7,'assigned',-1),(15,1,7,'completed',11),
    (16,2,7,'completed',1)) f(id,tenant_id,worker,status,age)
), requests AS (
  SELECT id,tenant_id,capacity,accepted_count,'gig_request_status.'||status AS request_status_key,
    now()-age*interval '24 hours' AS created_at
  FROM (VALUES (1,1,2,2,'filled',5),(8,1,1,1,'filled',1),(9,1,1,0,'open',10),
    (11,1,2,1,'open',5),(13,1,1,1,'cancelled',4),(15,1,1,1,'filled',13),
    (16,2,1,1,'filled',6),(17,4,1,1,'filled',3)
  ) r(id,tenant_id,capacity,accepted_count,status,age)
), providers(gig_assignment_id,external_status,last_reconciled_at) AS (
  VALUES (10,'completed',now()), (11,'assigned',now()), (12,'completed',now()+interval '1 hour')
), workers(id,user_account_id,worker_status_key) AS (
  VALUES (7,70,'gig_worker_status.active'), (8,80,'gig_worker_status.active')
)`;

async function main() {
  const db = new PGlite();
  try {
    for (const [tenant, actor, expected, shifts] of [
      [1, null, [5, 2, 1, 1, 1, 1, 0], [6, 3, 1, 2, 1, 2, 1]],
      [1, 70, [2, 1, 1, 0, 0, 1, 0], [3, 2, 1, 0, 1]],
      [1, 80, [3, 1, 0, 1, 1, 0, 0], [3, 1, 0, 2, 0]],
      [1, 99, [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0]],
      [3, 70, [1, 0, 0, 0, 0, 0, 1], [0, 0, 0, 0, 0]],
      [4, null, [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0]],
      [5, null, [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0]],
    ]) {
      const sql = (actor ? workerQuery : workspaceQuery)
        .replaceAll(":days", "10")
        .replaceAll("security.current_tenant_id()", String(tenant))
        .replaceAll("security.current_user_id()", String(actor))
        .replace("gig.gig_application a", "apps a")
        .replaceAll("gig.gig_assignment g", "assignments g")
        .replace("gig.gig_request r", "requests r")
        .replace("gig.gig_assignment a", "assignments a")
        .replace("gig.external_fulfilment_reference f", "providers f")
        .replaceAll("gig.gig_worker_profile w", "workers w");
      const {
        rows: [row],
      } = await db.query(fixture + sql);
      assert.deepEqual(
        [
          row.due,
          row.completed,
          row.due_cancelled,
          row.overdue,
          row.provider_completed,
          ...(actor ? [] : [row.workers, row.repeat_workers]),
        ],
        shifts,
      );
      if (actor)
        assert.ok(
          !("workers" in row || "repeat_workers" in row || "fill_times" in row),
        );
      else if (tenant === 1)
        assert.deepEqual(row.fill_times, {
          single: {
            requests: 2,
            started: 1,
            filled: 1,
            first_hours: 0,
            full_hours: 0,
            conflicts: 0,
          },
          multiple: {
            requests: 2,
            started: 2,
            filled: 1,
            first_hours: 36,
            full_hours: 120,
            conflicts: 0,
          },
        });
      else if (tenant === 4) {
        assert.equal(row.fill_times.single.conflicts, 1);
        assert.equal(row.fill_times.single.first_hours, null);
        assert.equal(row.fill_times.single.full_hours, null);
      } else assert.deepEqual(row.fill_times, {});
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
    console.log("Gig outcomes passed seven inline PostgreSQL cases.");
  } finally {
    await db.close();
  }
}
main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
