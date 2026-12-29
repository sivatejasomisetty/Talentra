import test from "node:test";
import assert from "node:assert/strict";
import { outcomes } from "./app/monthly-outcomes.mjs";
import { scenario } from "./app/benchmark/scenario.mjs";

test("combine counts before division, preserve empty months and omit earlier cohorts", () => {
  const series = outcomes(
    [
      { month: "2025-10", value: 100, joined: 80 },
      { month: "2025-11", value: 1, joined: 1 },
      { month: "2025-11", value: 3, joined: 0 },
      { month: "2026-01", value: 96, joined: 0 },
    ],
    "2026-02-01T00:30:00+05:30",
    3,
  );
  assert.deepEqual(
    series.points.map(({ key, rate, partial }) => [key, rate, partial]),
    [
      ["2025-11", 25, false],
      ["2025-12", null, false],
      ["2026-01", 0, true],
    ],
  );
  assert.equal(series.rate, 1);
  assert.equal(series.value, 100);
  assert.equal(series.joined, 1);
});

test("do not imply a rate without applications or permit more joined than submitted", () => {
  const at = "2024-02-29T23:59:59.999Z";
  const series = outcomes([], at, "2024-01-15");
  assert.equal(series.rate, null);
  assert.deepEqual(
    series.points.map((p) => p.partial),
    [true, false],
  );
  for (const joined of [-1, 3, 0.5, null])
    assert.throws(
      () => outcomes([{ month: "2024-02", value: 2, joined }], at, 3),
      /Invalid monthly/,
    );
});

test("each source reconciles to simulation milestones across all statuses", () => {
  const at = "2026-12-22T15:48:44Z";
  const demo = scenario(at);
  for (const channel of new Set(demo.cells.map((row) => row[1]))) {
    const from = "2026-09-24";
    const included = ([date, source]) => date >= from && channel === source;
    const selected = demo.cells
      .filter(included)
      .map(([date, , stage, value]) => ({
        month: date.slice(0, 7),
        value,
        joined: stage === "joined" ? value : 0,
      }));
    const { points } = outcomes(selected, at, from);
    for (const point of points) {
      const counts = demo.cohorts.filter(
        (row) => included(row) && row[0].startsWith(point.key),
      );
      assert.equal(
        point.value,
        counts.reduce((n, [, , stages]) => n + stages[0], 0),
      );
      assert.equal(
        point.joined,
        counts.reduce((n, [, , stages]) => n + stages[5], 0),
      );
    }
  }
});
