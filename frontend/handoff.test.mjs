import { readFileSync } from "node:fs";
import test from "node:test";
import assert from "node:assert/strict";
import { batchPlan, matchesHandoff } from "./app/evidence/handoff.mjs";
const read = (path) =>
  JSON.parse(readFileSync(new URL("./app/" + path + ".json", import.meta.url)));

test("show the archived prefix only with matching saved evidence and no private fields", () => {
  const evidence = read("evidence/handoff");
  const snapshot = read("benchmark/results"),
    archive = read("studio/archive"),
    map = read("studio/map");
  const matches = (data) =>
    matchesHandoff(data, snapshot, archive, map.version);
  assert.ok(matches(evidence));
  for (const stale of [
    { captured: null },
    { checkout: "V000" },
    { version: "V999" },
    { grants: 1001 },
    { rls: 0 },
    { jobs: 0 },
    { applications: 0 },
    { checkedCells: 0 },
    { profiles: 0 },
    { tables: 0 },
    { filename: "private" },
  ]) {
    assert.equal(matches({ ...evidence, ...stale }), false);
  }
});

test("every planned batch follows the verified prefix through the last application", () => {
  for (const done of [1000000, 3100000, 3100137, 4999999]) {
    for (const size of [25000, 50000, 100000]) {
      const { count } = batchPlan(done, size, 1);
      let previous = done;
      for (let i = 1; i <= count; i++) {
        const plan = batchPlan(done, size, i);
        assert.equal(plan.first, previous + 1);
        assert.ok(
          plan.last >= plan.first && plan.last - plan.first + 1 <= size,
        );
        assert.equal(plan.last + plan.after, 5000000);
        previous = plan.last;
      }
      assert.equal(previous, 5000000);
      assert.throws(() => batchPlan(done, size, count + 1));
    }
  }
  for (const args of [
    [5000000, 50000, 1],
    [0, 50000, 1],
    [3100000, 0, 1],
    [3100000, 50000, 0],
    [3100000, 50000, 1.5],
  ])
    assert.throws(() => batchPlan(...args));
});
