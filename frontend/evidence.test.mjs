import { readFileSync } from "node:fs";
import test from "node:test";
import assert from "node:assert/strict";
import { project } from "./app/evidence/data.mjs";
const snapshot = JSON.parse(
  readFileSync(new URL("./app/benchmark/results.json", import.meta.url)),
);
test("only matching category data enables family comparisons", () => {
  const archive = JSON.parse(
    readFileSync(new URL("./app/studio/archive.json", import.meta.url)),
  );
  const market = project(null, snapshot, archive).market;
  assert.equal(market.jobs.Software, 20000);
  assert.equal(
    market.rows
      .filter((r) => r[0] === "Software")
      .reduce((n, r) => n + r[4], 0),
    10000,
  );
  const fallback = { "All jobs": snapshot.jobs };
  assert.deepEqual(
    project(null, snapshot, { ...archive, at: "stale" }).market.jobs,
    fallback,
  );
  archive.rows[0][6]++;
  archive.rows[1][6]--;
  assert.deepEqual(project(null, snapshot, archive).market.jobs, fallback);
});
function capture() {
  return {
    run: "20261226T120000Z",
    captured: snapshot.at,
    bytes: 100,
    checks: { "Benchmark reconciliation": "pass" },
    market: {
      jobs: { Software: 1 },
      rows: [["Software", "2026-12", "direct", 8, 1, 5, 2]],
    },
    audit: {
      jobs: 1,
      applications: 8,
      profiles: 8,
      applicants: 7,
      broken: 0,
      missing: 0,
      unassigned: 0,
    },
    plans: { Q01: { rows: 1, p50: 3, p95: 5, p99: 8, extra: "private" } },
    ignored: "private",
  };
}
test("released month cells reconcile", () => {
  const m = project(null, snapshot);
  assert.equal(
    m.market.rows.reduce((s, r) => s + r[3], 0),
    snapshot.total,
  );
  assert.equal(
    m.market.rows.reduce((s, r) => s + r[4], 0),
    snapshot.cells
      .filter((r) => r[2] === "joined")
      .reduce((s, r) => s + r[3], 0),
  );
});
test("only verified capture replaces saved data and private plan details stay local", () => {
  const raw = capture();
  assert.equal(project(raw, snapshot).audit.applications, 8);
  assert.ok(!JSON.stringify(project(raw, snapshot)).includes("private"));
  raw.checks = {};
  assert.equal(project(raw, snapshot).audit.applications, snapshot.total);
});
test("reject corrupt capture counts, duplicate buckets, inverted timings and unknown families", () => {
  for (const mutate of [
    (r) => (r.audit.missing = 9),
    (r) => (r.market.rows[0][4] = 2),
    (r) => r.market.rows.push(r.market.rows[0]),
    (r) => (r.plans.Q01.p99 = 1),
    (r) => (r.market.rows[0][0] = "unknown"),
  ]) {
    const r = capture();
    mutate(r);
    assert.throws(() => project(r, snapshot));
  }
});
