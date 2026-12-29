import test from "node:test";
import assert from "node:assert/strict";
import { bySource, compareSources } from "./app/source-metrics.mjs";

test("Different channel sizes require a weighted overall rate and distinct denominators", () => {
  const rows = bySource([
    ["2026-11-01", "Campus", "joined", 1],
    ["2026-11-02", "Campus", "applied", 99],
    ["2026-11-02", "Referral", "joined", 1],
    ["2026-11-03", "Referral", "joined", 1],
    ["2026-11-03", "Referral", "withdrawn", 8],
  ]);
  const rate = compareSources(rows, "rate");
  assert.equal(rate.reference, 3 / 110);
  assert.deepEqual(
    rate.series.map((r) => r.ratio),
    [0.01, 0.2],
  );
  assert.deepEqual(
    compareSources(rows, "share").series.map((r) => r.ratio),
    [1 / 3, 2 / 3],
  );
  assert.deepEqual(
    compareSources(rows, "volume").series.map((r) => r.ratio),
    [100 / 110, 10 / 110],
  );
});

test("No submissions, no joins and zero share are separate cases", () => {
  assert.equal(compareSources([], "rate").reference, null);
  const rows = [{ label: "Campus", value: 5, joined: 0 }];
  assert.equal(compareSources(rows, "rate").series[0].ratio, 0);
  assert.equal(compareSources(rows, "share").series[0].ratio, null);
  rows.push({ label: "Direct", value: 10, joined: 1 });
  assert.equal(compareSources(rows, "share").series[0].ratio, 0);
});
