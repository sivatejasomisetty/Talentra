import assert from "node:assert/strict";
import test from "node:test";
import { previewData, validateOverview } from "./app/data.js";
import { ageSummary, checkAge } from "./app/job-age.mjs";
import { build, aggregate } from "./app/insights/series.mjs";

test("Only open jobs strictly older than the cutoff count toward the rate", () => {
  const { bands } = previewData.open_job_age;
  assert.deepEqual(ageSummary(bands, 30), { total: 100, older: 36, quiet: 5 });
  assert.deepEqual(ageSummary(bands, 90), { total: 100, older: 3, quiet: 1 });
  assert.deepEqual(
    ageSummary(
      bands.map((b) => ({ ...b, jobs: 0, without_applications: 0 })),
      30,
    ),
    { total: 0, older: 0, quiet: 0 },
  );
});

test("Published jobs reconcile exactly with open and excluded jobs", () => {
  validateOverview(previewData);
  validateOverview({ ...previewData, open_job_age: null });
  for (const mutate of [
    (a) => a.expired++,
    (a) => a.bands.reverse(),
    (a) => a.bands.pop(),
    (a) => (a.bands[0].without_applications = 18),
    (a) => (a.bands[1].jobs = 2.4),
    (a) => (a.missing_date = null),
    (a) => (a.scheduled = -1),
  ]) {
    const sample = structuredClone(previewData);
    mutate(sample.open_job_age);
    assert.throws(() => validateOverview(sample), /Open job counts/);
  }
  for (const [applications, joined] of [
    [120, 11],
    [95, 12],
  ]) {
    assert.throws(() =>
      checkAge(previewData.open_job_age, {
        published_jobs: 124,
        joined,
        applications,
      }),
    );
  }
});

test("Every simulated job age snapshot matches the end-of-period KPI", () => {
  const history = build("2026-12-22T12:00:00Z");
  assert.equal(history.length, 365);
  for (const [i, row] of history.entries()) {
    const { total, older } = ageSummary(row.jobAges, 30);
    const result = aggregate(11, history.slice(Math.max(0, i - 30), i + 1));
    assert.equal(result.a, older);
    assert.equal(result.b, total);
    for (const band of row.jobAges)
      assert.ok(band.without_applications <= band.jobs);
    if (i) {
      const yesterday = history[i - 1].values[11][1];
      assert.ok(total <= yesterday + row.values[10][1]);
    }
  }
});
