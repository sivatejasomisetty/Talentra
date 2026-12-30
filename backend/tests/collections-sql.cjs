// Run the API aggregate against isolated inline fixtures. Live role policies
// and provider reconciliation still require independent staging evidence.
const { PGlite } = require("@electric-sql/pglite");
const { execFileSync } = require("node:child_process");
const assert = require("node:assert/strict");
const [sql, licences] = JSON.parse(
  execFileSync(
    process.argv[2] || "python",
    [
      "-c",
      "import json; from app.api.v1.operations import COLLECTIONS, LICENCES; print(json.dumps([COLLECTIONS, LICENCES]))",
    ],
    { cwd: require("node:path").resolve(__dirname, ".."), encoding: "utf8" },
  ),
);

async function checkSeats(db) {
  const { seatUsage } = await import("../../frontend/app/seats.mjs");
  const fixture = `WITH plans(id,plan_name) AS (VALUES (1,'Team')),
    licences(id,tenant_id,plan_id,licence_status_key,maximum_users,maximum_devices_per_user) AS (
      VALUES ('a',1,1,'licence_status.active',4,2),('b',1,1,'licence_status.active',2,1),
        ('c',2,1,'licence_status.active',50,1),('d',1,1,'licence_status.suspended',10,1)
    ), allocations(licence_id,tenant_id,allocated_at,released_at) AS (
      VALUES ('a',1,now(),null), ('a',1,now()-interval '1 hour',now()),
        ('a',1,now()+interval '1 hour',null), ('a',2,now(),null),
        ('b',1,now(),now()+interval '1 hour'), ('d',1,now(),null)
    ), periods(licence_id,period_status_key,period_start,period_end) AS (
      VALUES ('a','subscription_period_status.active',now(),now()+interval '1 day'),
        ('b','subscription_period_status.active',now()-interval '1 day',now()),
        ('b','subscription_period_status.cancelled',now(),now()+interval '1 day')
    ) SELECT now() AS cutoff, report.* FROM (`;
  const { rows } = await db.query(
    fixture +
      licences
        .replace("licensing.seat_allocation", "allocations")
        .replace("licensing.subscription_period", "periods")
        .replace("licensing.licence", "licences")
        .replace("billing.subscription_plan", "plans")
        .replace("security.current_tenant_id()", "1") +
      ") report",
  );
  const usage = seatUsage(
    JSON.parse(JSON.stringify(rows)),
    rows[0].cutoff.toISOString(),
  );
  assert.deepEqual(
    [usage.capacity, usage.occupied, usage.available, usage.uncovered],
    [6, 2, 3, 2],
  );
  assert.deepEqual(
    usage.plans
      .filter((p) => p.review)
      .map((p) => p.id)
      .sort(),
    ["b", "d"],
  );
  console.log(
    "Seat allocations and subscription boundaries reconciled with the browser calculation.",
  );
}
const orders = `(SELECT id,tenant_id,currency_code,amount::numeric(14,2) AS amount,
  'payment_status.'||status AS payment_status_key, now()-interval '2 days' AS created_at
  FROM (VALUES (1,1,'INR',8000,'succeeded'),(2,1,'INR',4500,'succeeded'),
  (3,1,'INR',900,'pending'),(4,1,'USD',140,'succeeded'),(5,2,'INR',2000,'succeeded'),
  (6,3,'EUR',5,'succeeded'),(7,3,'EUR',800,'succeeded'),(8,4,'GBP',100,'failed'),
  (9,5,'INR',20,'succeeded'),(10,7,'GBP',100,'succeeded')) x(id,tenant_id,currency_code,amount,status))`;
const refunds = `(SELECT payment_order_id,currency_code,amount::numeric(14,2) AS amount,
  'refund_status.'||status AS refund_status_key, now() AS created_at,
  CASE WHEN payment_order_id=10 THEN 'repeat' ELSE amount::text END AS provider_ref
  FROM (VALUES (1,'INR',250,'processed'),(1,'INR',500,'processed'),(1,'INR',50,'requested'),
  (2,'INR',15,'failed'),(5,'INR',21,'processed'),(6,'EUR',5.01,'processed'),
  (8,'GBP',2,'processed'),(9,'USD',4,'processed'),(10,'GBP',2,'processed'),(10,'GBP',2,'processed'))
  x(payment_order_id,currency_code,amount,status))`;
async function run() {
  const db = new PGlite();
  try {
    const report = async (tenant) =>
      (
        await db.query(
          sql
            .replace("billing.payment_order", orders)
            .replace("billing.refund", refunds)
            .replace("security.current_tenant_id()", String(tenant)),
        )
      ).rows;
    assert.deepEqual(await report(1), [
      {
        currency_code: "INR",
        gross: "12500.00",
        refunded: "750.00",
        conflicts: 0,
      },
      { currency_code: "USD", gross: "140.00", refunded: "0", conflicts: 0 },
    ]);
    for (const tenant of [3, 4, 5, 7])
      assert.equal((await report(tenant))[0].conflicts, 1);
    assert.deepEqual(await report(6), []);
    await checkSeats(db);
    console.log(
      "Collections reconciled partial refunds and rejected excessive, unpaid and currency-mismatched refunds.",
    );
  } finally {
    await db.close();
  }
}
run().catch((err) => {
  console.error(err.message);
  process.exitCode = 1;
});
