import test from "node:test";
import assert from "node:assert/strict";
import {
  sampleQueue,
  changeHiring,
  initialHiring,
  remaining,
  personalId,
} from "./app/login/hiring-demo.mjs";

test("The two public job totals reconcile across the same pages as the recruiter queue", () => {
  assert.deepEqual(
    initialHiring.map((job) => job.applications.length),
    [128, 86],
  );
  for (const job of initialHiring) {
    const seen = new Set();
    for (let i = 0; i < job.applications.length; i += 25) {
      const report = sampleQueue(job, "all", i);
      for (const row of report.items) seen.add(row.id);
    }
    assert.equal(seen.size, job.applications.length);
    const backlog = sampleQueue(job, "aged", 0);
    assert.ok(
      backlog.selected > 0 && backlog.selected < backlog.counts.applied,
    );
  }
});
test("One worker decision updates both roles and the last position can only be used once", () => {
  const move = (jobs, id, version, stage, type = "review") =>
    changeHiring(jobs, { type, id, version, stage, job: "FE" });
  const offered = move(initialHiring, personalId, 1, "offered");
  assert.equal(sampleQueue(offered[0], "interview", 0).selected, 8);
  assert.equal(sampleQueue(offered[0], "offered", 0).selected, 6);
  assert.equal(move(offered, personalId, 1, "withdrawn", "withdraw"), offered);
  const other = offered[0].applications.find(
    (row) => row.id !== personalId && row.stage === "offered",
  );
  assert.equal(move(offered, other.id, 1, "withdrawn", "withdraw"), offered);
  const joined = move(offered, personalId, 2, "joined");
  assert.equal(remaining(joined[0]), 0);
  assert.equal(move(joined, other.id, 1, "joined"), joined);
  assert.equal(move(joined, personalId, 3, "withdrawn", "withdraw"), joined);
  const withdrawn = move(offered, personalId, 2, "withdrawn", "withdraw");
  assert.equal(move(withdrawn, personalId, 3, "joined"), withdrawn);
  assert.equal(changeHiring(withdrawn, { type: "reset" }), initialHiring);
});
