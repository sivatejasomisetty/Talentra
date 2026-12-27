import test from "node:test";
import assert from "node:assert/strict";
import { rates, percent } from "./app/progression.mjs";

const cohort = () => ({
  tenant_id: "workspace",
  as_of: "2026-04-01T00:00:00Z",
  since: "2026-01-01T00:00:00Z",
  submitted: 100,
  missing: 0,
  shortlist_to_interview: 20,
  interview_to_offer: 8,
  offer_to_join: 5,
  stages: [
    ["applied", 60, 100],
    ["screening", 0, 40],
    ["shortlisted", 20, 40],
    ["interview", 12, 20],
    ["offered", 3, 8],
    ["joined", 5, 5],
    ["rejected", 0, 0],
    ["withdrawn", 0, 0],
  ].map(([key, current, reached]) => ({ key, current, reached })),
});

test("current status is exclusive and progression uses event denominators", () => {
  const report = cohort();
  const pairs = rates(report, "workspace", 90);
  assert.equal(percent(report.stages[2].current, report.submitted), "20%");
  assert.equal(percent(report.stages[2].reached, report.submitted), "40%");
  assert.deepEqual(
    pairs.map((r) => percent(r.numerator, r.base)),
    ["50%", "40%", "62.5%"],
  );
  report.offer_to_join = 4;
  assert.equal(rates(report, "workspace", 90)[2].unpaired, 1);
  assert.equal(percent(0, 0), "Unavailable");
});
test("refuse crossed workspaces, stale time windows and impossible totals", () => {
  for (const patch of [
    { tenant_id: "foreign" },
    { since: "bad" },
    { submitted: 99 },
    { missing: 1 },
    { offer_to_join: 6 },
    { interview_to_offer: -1 },
  ]) {
    assert.throws(() => rates({ ...cohort(), ...patch }, "workspace", 90));
  }
  const report = cohort();
  report.stages[0].key = "joined";
  assert.throws(() => rates(report, "workspace", 90));
});
