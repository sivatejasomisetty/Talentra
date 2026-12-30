import test from "node:test";
import assert from "node:assert/strict";
import { rates, percent } from "./app/progression.mjs";
import { progressionCsv } from "./app/progression-export.mjs";

const cohort = () => ({
  tenant_id: "workspace",
  as_of: "2026-04-01T00:00:00Z",
  since: "2026-01-01T00:00:00Z",
  submitted: 100,
  missing: 0,
  response: {
    changed: 40,
    median_hours: 6,
    waiting: 60,
    overdue: 12,
    oldest_hours: 240,
  },
  postings: {
    posted_jobs: 8,
    post_applications: 70,
    jobs_with_applications: 5,
  },
  speed: {
    joined_jobs: 3,
    median_application_hours: 24,
    median_join_hours: 340,
    milestones: [
      { day: 7, eligible: 7, applied: 4, joined: 0 },
      { day: 14, eligible: 6, applied: 4, joined: 1 },
      { day: 30, eligible: 4, applied: 3, joined: 2 },
      { day: 60, eligible: 2, applied: 2, joined: 1 },
    ],
  },
  screen_to_shortlist: 40,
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

test("CSV preserves UTC cutoffs and distinguishes missing values from zero", () => {
  const data = cohort();
  data.as_of = "2026-04-01T05:30:00.012345+05:30";
  data.since = "2026-01-01T05:30:00.012345+05:30";
  data.extra = "private-field";
  const csv = progressionCsv(data, "workspace", 90);
  assert.doesNotMatch(csv, /private-field|workspace|undefined|NaN|Infinity/);
  assert.match(csv, /2026-01-01T00:00:00.012345Z,2026-04-01T00:00:00.012345Z/);
  assert.match(csv, /Join by day 7,0,percent,0,7,/);
  assert.match(csv, /Offer to join,62.5,percent,5,8,/);
  assert.throws(() => progressionCsv(data, "other", 90));
  assert.throws(() => progressionCsv(data, "workspace", 30));
  data.offer_to_join = 6;
  assert.throws(() => progressionCsv(data, "workspace", 90));
});

test("current status is exclusive and progression uses event denominators", () => {
  const report = cohort();
  const pairs = rates(report, "workspace", 90);
  assert.equal(percent(report.stages[2].current, report.submitted), "20%");
  assert.equal(percent(report.stages[2].reached, report.submitted), "40%");
  assert.deepEqual(
    pairs.map((r) => percent(r.numerator, r.base)),
    ["100%", "50%", "40%", "62.5%"],
  );
  report.offer_to_join = 4;
  assert.equal(rates(report, "workspace", 90)[3].unpaired, 1);
  assert.equal(rates(report, "workspace", 90)[3].unmatched, 4);
  assert.match(
    progressionCsv(report, "workspace", 90),
    /Offer to join without recorded progression,4,applications,/,
  );
  assert.equal(percent(0, 0), "Unavailable");
  assert.equal(percent(1, 100000), "<0.01%");
  assert.equal(percent(99999, 100000), ">99.99%");
});
test("zero starts differ from complete and zero conversion in the export", () => {
  const report = cohort();
  report.offer_to_join = 0;
  const csv = () => progressionCsv(report, "workspace", 90);
  assert.match(
    csv(),
    /Screen to shortlist without recorded progression,0,applications,/,
  );
  assert.match(
    csv(),
    /Offer to join without recorded progression,8,applications,/,
  );
  report.stages[4].reached = 0;
  report.stages[4].current = 0;
  report.stages[3].current += 3;
  report.interview_to_offer = 0;
  assert.match(
    csv(),
    /Offer to join without recorded progression,,applications,,,No recorded source stage/,
  );
  assert.match(csv(), /Offer to join unpaired,5,applications,/);
});
test("response coverage, time limits and jobs with submissions must reconcile", () => {
  for (const [group, patch] of [
    ["response", { waiting: 61, changed: 39 }],
    ["response", { changed: 41 }],
    ["response", { median_hours: null }],
    ["response", { median_hours: -1 }],
    ["response", { oldest_hours: 2161 }],
    ["response", { oldest_hours: 168 }],
    ["response", { overdue: 61 }],
    ["postings", { posted_jobs: 4 }],
    ["postings", { post_applications: 101 }],
    ["postings", { jobs_with_applications: 0 }],
    ["postings", { post_applications: 4 }],
    ["postings", { posted_jobs: "8" }],
  ]) {
    const data = cohort();
    Object.assign(data[group], patch);
    assert.throws(() => rates(data, "workspace", 90));
  }
  const data = cohort();
  Object.assign(data.response, {
    median_hours: 0,
    oldest_hours: 168,
    overdue: 0,
  });
  rates(data, "workspace", 90);
});
test("refuse crossed workspaces, stale time windows and impossible totals", () => {
  for (const patch of [
    { tenant_id: "foreign" },
    { since: "bad" },
    { submitted: 99 },
    { missing: 1 },
    { offer_to_join: 6 },
    { screen_to_shortlist: 41 },
    { interview_to_offer: -1 },
  ]) {
    assert.throws(() => rates({ ...cohort(), ...patch }, "workspace", 90));
  }
  const report = cohort();
  report.stages[0].key = "joined";
  assert.throws(() => rates(report, "workspace", 90));
});

test("publication milestones reconcile before display, even when older cohorts shrink", () => {
  for (const patch of [
    { joined_jobs: 6 },
    { median_join_hours: null },
    { median_join_hours: 2161 },
    { median_application_hours: -1 },
    { milestones: [] },
    { joined_jobs: 0, median_join_hours: null },
  ]) {
    const report = cohort();
    Object.assign(report.speed, patch);
    assert.throws(() => rates(report, "workspace", 90));
  }
  for (const patch of [
    { day: 15 },
    { eligible: 8 },
    { applied: 2 },
    { joined: 5 },
    { joined: -1 },
    { eligible: 5.1 },
  ]) {
    const report = cohort();
    Object.assign(report.speed.milestones[1], patch);
    assert.throws(() => rates(report, "workspace", 90));
  }
  const report = cohort();
  report.speed.median_application_hours = 0;
  rates(report, "workspace", 90);
  report.since = "2026-03-02T00:00:00Z";
  assert.throws(() => rates(report, "workspace", 30));
  Object.assign(report.speed.milestones[3], {
    eligible: 0,
    applied: 0,
    joined: 0,
  });
  rates(report, "workspace", 30);
});
