import test from "node:test";
import { placementSample } from "./app/login/placement-demo.mjs";
import assert from "node:assert/strict";
import { registration, validateCampus } from "./app/campus-data.mjs";
const snapshot_at = "2026-12-10T00:00:00Z";
test("One student share changes only the matching application and person counts", () => {
  const before = placementSample(false),
    after = placementSample(true);
  for (const key of ["students", "applications", "joined_students"])
    assert.equal(after[key], before[key] + 1);
  assert.equal(after.stages.joined, before.stages.joined + 1);
  assert.equal(after.employers, before.employers);
  assert.deepEqual(before.drives, after.drives);
  assert.deepEqual(placementSample(false), before);
});
const d = {
  id: "1",
  drive_status: "open",
  title: "Dec",
  registration_start: snapshot_at,
  registration_end: null,
  drive_date: null,
  assessed: 5,
  placed: 1,
  opted_in: 1,
  opted_out: 0,
  ineligible: 2,
  eligible: 1,
};
const valid = {
  snapshot_at,
  tenant_name: "University",
  applications: 6,
  students: 5,
  joined_students: 1,
  employers: 2,
  stages: { joined: 2, offered: 4 },
  drives: [d],
};
test("Separate people from applications and independent drive assessments", () => {
  validateCampus(valid);
  validateCampus({
    ...valid,
    applications: 0,
    students: 0,
    joined_students: 0,
    employers: 0,
    stages: {},
  });
  for (const change of [
    { students: 6 },
    { students: 0 },
    { employers: 7 },
    { joined_students: 3 },
    { stages: { joined: 6 } },
    { stages: { joined: 2, offered: 5 } },
    { drives: [d, d] },
    { drives: [{ ...d, placed: 2 }] },
    { drives: [{ ...d, eligible: -1, placed: 3 }] },
  ])
    assert.throws(() => validateCampus({ ...valid, ...change }));
});
test("Registration windows at the snapshot use inclusive start and exclusive end", () => {
  assert.equal(registration(d, snapshot_at), "Open");
  assert.equal(
    registration({ ...d, registration_end: snapshot_at }, snapshot_at),
    "Registration ended",
  );
  assert.equal(registration(d, "2026-12-09T23:59:59Z"), "Opening soon");
  assert.equal(
    registration({ ...d, drive_status: "cancelled" }, snapshot_at),
    "cancelled",
  );
});
