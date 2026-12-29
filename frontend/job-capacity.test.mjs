import assert from "node:assert/strict";
import { test } from "node:test";
import { jobCapacity } from "./app/job-capacity.mjs";
import { previewData, validateOverview } from "./app/data.js";
import {
  initialHiring,
  samplePostings,
  changeHiring,
} from "./app/login/hiring-demo.mjs";

test("excess joins do not mask gaps at other postings", () => {
  const result = jobCapacity([
    { positions: 1, applications: 5, joined: 3 },
    { positions: 3, applications: 1, joined: 1 },
    { positions: 2, applications: 0, joined: 0 },
  ]);
  assert.equal(result.covered, 2);
  assert.equal(result.positions, 6);
  assert.equal(result.gap, 4);
  assert.equal(result.excess, 2);
  assert.equal(jobCapacity([]).positions, 0);
});

test("the employer sees one more covered position after a successful recruiter decision", () => {
  const event = {
    type: "review",
    stage: "joined",
    job: "FE",
    id: "FE-076",
    version: 1,
  };
  const joined = changeHiring(initialHiring, event);
  assert.equal(jobCapacity(samplePostings(initialHiring)).covered, 4);
  assert.equal(jobCapacity(samplePostings(joined)).covered, 5);
  assert.equal(changeHiring(joined, event), joined);
  assert.equal(changeHiring(joined, { ...event, id: "FE-077" }), joined);
});

test("overview rejects invalid capacity and ambiguous job references", () => {
  validateOverview(previewData);
  for (const invalid of [
    { positions: 0 },
    { positions: 1.5 },
    { reference: " " },
    { reference: "ROLE-02" },
  ]) {
    const data = structuredClone(previewData);
    Object.assign(data.top_jobs_by_applications[0], invalid);
    assert.throws(() => validateOverview(data), /top-jobs/);
  }
});
