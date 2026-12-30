import test from "node:test";
import assert from "node:assert/strict";
import {
  changeSchedule,
  day,
  initialSchedule,
  sampleOutcomes,
} from "./app/login/gig-demo.mjs";

test("every reachable schedule reconciles applications, reservations and role scope", () => {
  const seen = new Set();
  function visit(state) {
    const key = JSON.stringify(state);
    if (seen.has(key)) return;
    seen.add(key);
    const { rows, capacity } = day(state);
    const personal = sampleOutcomes(rows, true);
    const org = sampleOutcomes(rows, false);
    assert.ok(personal.records.every((r) => !r.existing));
    assert.equal(org.counts.accepted - org.counts.cancelled, capacity.reserved);
    assert.equal(org.counts.applications, personal.counts.applications + 1);
    assert.equal(
      personal.counts.cancelled,
      rows.filter((r) => r.status === "cancelled").length,
    );
    for (const { counts: c, records } of [personal, org]) {
      assert.equal(
        c.applications,
        c.accepted + c.pending + c.rejected + c.withdrawn,
      );
      assert.equal(new Set(records.map((r) => r.id)).size, c.applications);
    }
    for (const { id } of rows)
      for (const action of [
        "apply",
        "accept",
        "cancel",
        "confirm",
        "deny",
        "withdraw",
        "reject",
      ])
        visit(changeSchedule(state, { id, action }));
  }
  visit(initialSchedule);
  assert.equal(seen.size, 79);
});

function play(steps) {
  return steps.reduce(
    (s, [id, action]) => changeSchedule(s, { id, action }),
    initialSchedule,
  );
}
test("Adjacent bookings fit. Confirmed cancellations release one reservation. Pending requests and denials keep it.", () => {
  const start = day(initialSchedule);
  assert.deepEqual(start.capacity, { places: 4, shifts: 3, reserved: 2 });
  assert.equal(start.rows[1].conflicts[0].id, "event");
  assert.equal(start.rows[2].available, true);
  const adjacent = day(
    play([
      ["close", "apply"],
      ["close", "accept"],
    ]),
  );
  assert.equal(adjacent.hours, 8);
  assert.deepEqual(
    adjacent.rows[1].conflicts.map((s) => s.id),
    ["event", "close"],
  );
  assert.equal(play([["stock", "apply"]]), initialSchedule);
  const request = [["event", "cancel"]];
  for (const steps of [request, [...request, ["event", "deny"]]]) {
    const s = play([...steps, ["stock", "apply"]]);
    assert.equal(s.stock, "open");
    assert.equal(day(s).capacity.reserved, 2);
    assert.equal(day(s).hours, 4);
  }
  const released = play([
    ...request,
    ["event", "confirm"],
    ["event", "confirm"],
  ]);
  assert.equal(day(released).capacity.reserved, 1);
  assert.equal(day(released).hours, 0);
  assert.equal(day(released).rows[1].available, true);
});
test("Review rechecks conflicts even when both applications came in before an assignment", () => {
  const pending = [
    ["event", "cancel"],
    ["event", "confirm"],
    ["stock", "apply"],
    ["close", "apply"],
  ];
  for (const [chosen, other] of [
    ["stock", "close"],
    ["close", "stock"],
  ]) {
    const result = play([...pending, [chosen, "accept"], [other, "accept"]]);
    assert.equal(result[other], "applied");
    assert.equal(day(result).capacity.reserved, 2);
    assert.equal(
      day(result).rows.find((s) => s.id === other).conflicts[0].id,
      chosen,
    );
    assert.equal(changeSchedule(result, { action: "reset" }), initialSchedule);
  }
});
test("Withdrawal, rejection and acceptance cannot be undone by stale commands", () => {
  for (const [action, status] of [
    ["withdraw", "withdrawn"],
    ["reject", "rejected"],
    ["accept", "assigned"],
  ]) {
    const result = play([
      ["close", "apply"],
      ["close", action],
      ["close", "withdraw"],
      ["close", "apply"],
      ["close", "accept"],
    ]);
    assert.equal(result.close, status);
    assert.equal(day(result).hours, status === "assigned" ? 8 : 4);
  }
});
