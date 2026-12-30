import test from "node:test";
import assert from "node:assert/strict";
import { seatUsage } from "./app/seats.mjs";

const asOf = "2027-01-01T00:00:00Z";
const team = {
  id: "a",
  plan_name: "Team",
  maximum_users: 25,
  occupied: 18,
  maximum_devices_per_user: 2,
  status: "active",
  period_end: "2027-02-01T00:00:00Z",
};
test("active seat usage uses sums, coverage and per-plan excess stay separate", () => {
  const usage = seatUsage(
    [
      team,
      { ...team, id: "b", maximum_users: 5, occupied: 6 },
      { ...team, id: "c", period_end: null, maximum_users: 10, occupied: 4 },
      { ...team, id: "d", status: "suspended", occupied: 1 },
      { ...team, id: "e", status: "expired", occupied: 0, period_end: null },
    ],
    asOf,
  );
  assert.equal(usage.occupied, 28);
  assert.equal(usage.capacity, 40);
  assert.equal(usage.available, 7);
  assert.equal(usage.excess, 1);
  assert.equal(usage.uncovered, 5);
  assert.deepEqual(
    usage.plans.filter((p) => p.review).map((p) => p.id),
    ["b", "c", "d"],
  );
});
test("reject duplicated licences, stale periods and invalid values", () => {
  assert.equal(seatUsage([team, team], asOf), null);
  for (const patch of [
    { occupied: -1 },
    { occupied: 1.5 },
    { maximum_users: 0 },
    { status: "pending" },
    { period_end: asOf },
    { period_end: "invalid" },
  ])
    assert.equal(seatUsage([{ ...team, ...patch }], asOf), null);
  assert.equal(seatUsage([team], "invalid"), null);
  assert.equal(seatUsage([], asOf).capacity, 0);
});
