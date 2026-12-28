import { readFileSync } from "node:fs";
import test from "node:test";
import assert from "node:assert/strict";
import { indicators, percent } from "./app/evidence/scorecard.mjs";
import { roles } from "./app/login/roles.js";
import { saved } from "./app/evidence/data.mjs";
const read = (file) => JSON.parse(readFileSync(new URL(file, import.meta.url)));
const { people, metrics } = read("./app/evidence/decisions.json");
const release = read("./app/benchmark/results.json");

test("Every sign-in view has a decision and linked KPI, with no implicit role grants", () => {
  assert.deepEqual(
    people.map((p) => p.role).sort(),
    roles.map((r) => r[1]).sort(),
  );
  assert.equal(metrics.length, 50);
  for (const p of people) {
    const metric = metrics[p.metric - 1];
    assert.equal(Number(metric.id), p.metric);
    assert.ok(metric.formula && metric.rule && p.test && p.boundary);
  }
});

test("Reconcile all scorecard measures to the same cohort and count current joins once", () => {
  const { market, audit } = saved(release);
  const rows = indicators(audit, market);
  assert.equal(
    rows[0].numerator,
    release.cells
      .filter((c) => c[2] === "joined")
      .reduce((s, r) => s + r[3], 0),
  );
  for (const row of rows) assert.ok(row.numerator <= row.denominator);
  assert.throws(() =>
    indicators({ ...audit, missing: audit.applications + 1 }, market),
  );
  assert.throws(() => indicators(audit, { rows: [] }));
  assert.throws(() =>
    indicators(audit, { rows: [["All", "2026-10", "direct", 1, 1, 1, 1]] }),
  );
});
test("Empty denominators and tiny defect rates cannot be mistaken for zero or full coverage", () => {
  assert.equal(percent(0, 0), "—");
  assert.equal(percent(1, 5000000), "<0.01%");
  assert.equal(percent(4999999, 5000000), ">99.99%");
  assert.equal(percent(1, 8), "12.50%");
});
