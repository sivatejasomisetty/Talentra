import test from "node:test";
import assert from "node:assert/strict";
import { validateQueue } from "./app/queue.mjs";
const row = {
  id: "one",
  stage: "applied",
  submitted_at: "2026-12-01T11:00:00Z",
  row_version: 1,
};
const report = {
  as_of: "2026-12-08T11:00:00Z",
  job_id: "job",
  tenant_id: "team",
  focus: "all",
  page_offset: 0,
  total: 1,
  aged: 1,
  counts: { applied: 1 },
  items: [row],
};
const check = (changes = {}, focus = "all", offset = 0) =>
  validateQueue({ ...report, ...changes }, "job", "team", focus, offset);
test("Queue counts describe the job before filters and across pages", () => {
  assert.equal(check({ focus: "aged" }, "aged").selected, 1);
  assert.equal(
    check(
      {
        counts: { applied: 26, screening: 3 },
        total: 29,
        page_offset: 25,
        focus: "applied",
      },
      "applied",
      25,
    ).selected,
    26,
  );
  assert.equal(check({ focus: "joined", items: [] }, "joined").selected, 0);
  assert.equal(check({ counts: {}, items: [], total: 0, aged: 0 }).selected, 0);
  assert.equal(
    check({
      items: Array.from({ length: 25 }, (_, i) => ({ ...row, id: String(i) })),
      counts: { applied: 25 },
      total: 25,
      aged: 25,
    }).selected,
    25,
  );
});
test("Reject the wrong tenant, job, page, filters, visible rows or impossible stage totals", () => {
  for (const changes of [
    { tenant_id: "x" },
    { job_id: "x" },
    { focus: "joined" },
    { page_offset: 25 },
    { as_of: "invalid" },
    { total: 2 },
    { total: 1.1 },
    { aged: 2 },
    { counts: { hired: 1 } },
    { counts: { applied: -1 } },
    { items: [] },
    { items: [row, row], total: 2, aged: 2, counts: { applied: 2 } },
    { items: [{ ...row, submitted_at: "2026-12-09T00:00:00Z" }] },
    { items: [{ ...row, stage: "joined" }] },
  ])
    assert.throws(() => check(changes), /queue/);
});
test("Seven-day cutoff cannot include younger applications or omit older visible ones", () => {
  const younger = { ...row, submitted_at: "2026-12-01T11:00:00.001Z" };
  assert.throws(
    () => check({ items: [younger], focus: "aged" }, "aged"),
    /queue/,
  );
  assert.throws(() => check({ items: [younger] }), /queue/);
  assert.throws(
    () =>
      check({
        aged: 0,
        items: [{ ...row, submitted_at: "2026-12-01T10:59:59Z" }],
      }),
    /queue/,
  );
  assert.equal(check({ aged: 0, items: [younger] }).selected, 1);
});
