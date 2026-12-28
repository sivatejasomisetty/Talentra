import test from "node:test";
import assert from "node:assert/strict";
import { comparison, historical } from "./app/evidence/trial.mjs";

function example() {
  const row = {
    samples: [5, 3, 4, 1, 2],
    p50: 3,
    p95: 4.8,
    p99: 4.96,
    sql: "private",
    buffers: {
      hits: 1,
      reads: 2,
      temp_reads: 3,
      temp_writes: 4,
      extra: "private",
    },
  };
  return {
    status: "pass",
    trial: {
      kind: "recruiter-paired-v1",
      same_counts: true,
      jobs: 60,
      applications: 10,
      rows: 50,
      captured: "2026-12-28T11:00:00+05:30",
      baseline: row,
      candidate: structuredClone(row),
    },
  };
}
test("Project only verified paired summaries and compute the UTC cutoff", () => {
  const report = comparison(example());
  assert.equal(report.status, "pass");
  assert.equal(report.captured, "2026-12-28T05:30:00.000Z");
  assert.equal(report.candidate.buffers.temp_reads, 3);
  assert.doesNotMatch(JSON.stringify(report), /private|samples/);
  assert.equal(comparison(null), null);
  assert.deepEqual(comparison({ ...example(), status: "failed" }), {
    status: "failed",
  });
});
test("Withhold empty, conflicting or malformed comparisons", () => {
  for (const change of [
    (r) => (r.same_counts = false),
    (r) => (r.rows = 49),
    (r) => (r.jobs = 0),
    (r) => (r.applications = 0),
    (r) => r.baseline.samples.pop(),
    (r) => (r.candidate.p95 = 3),
    (r) => (r.baseline.buffers.hits = -1),
    (r) => (r.baseline.samples[1] = Infinity),
    (r) => (r.candidate.p99 = NaN),
    (r) => (r.captured = "invalid"),
    (r) => (r.kind = "other"),
  ]) {
    const x = example();
    change(x.trial);
    assert.deepEqual(comparison(x), { status: "invalid" });
  }
  assert.equal(historical({}), null);
});
