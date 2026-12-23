import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import {
  build,
  aggregate,
  summarize,
  units,
  shift,
  format,
} from "./app/insights/series.mjs";
const read = (path) => JSON.parse(readFileSync(new URL(path, import.meta.url)));
const days = build(read("./app/benchmark/results.json").at);
const catalog = read("./app/insights/catalog.json");
test("one metric per register ID and contiguous UTC history", () => {
  assert.equal(days.length, 365);
  assert.deepEqual(
    catalog.map((r) => r.id),
    Array.from({ length: 50 }, (_, i) => i + 1),
  );
  for (const r of catalog)
    assert.ok(r.formula && r.rule && r.source && r.roles.length && r.action);
  days.forEach((d, i) => assert.equal(d.date, shift(days[0].date, i)));
});
for (const n of [1, 10, 30, 90, 365])
  test("bounded outputs and comparable periods for " + n + " days", () => {
    const rows = days.slice(-n);
    for (const { id } of catalog) {
      const { now, before, trend } = summarize(
        id,
        rows,
        days.slice(-2 * n, -n),
      );
      if (n * 2 > 365) assert.equal(before.value, null);
      for (const { value } of [now, before, ...trend]) {
        assert.doesNotMatch(format(id, value), /NaN|undefined|Infinity/);
        if (value == null) continue;
        assert.ok(Number.isFinite(value) && value >= 0);
        if (!units[id]) assert.ok(value <= 100.000001);
        if (id === 32) assert.ok(value >= 1 && value <= 5);
      }
    }
    const m = (id) => aggregate(id, rows);
    assert.equal(m(1).a, m(5).a);
    assert.equal(m(4).b, m(6).a);
    assert.ok(m(4).a <= m(7).a && m(7).a <= m(4).b);
    assert.equal(m(37).value, m(44).b - m(44).a);
    if (n === 30) assert.equal(m(38).a, m(37).value);
    if (n <= 30) assert.equal(m(14).value, null);
    if (n <= 7) assert.equal(m(18).value, null);
  });
test("weighted median, pooled rate and ending stock", () => {
  const rows = [1, 3].map((n) => ({
    values: { 2: [[[n, n]]], 5: [1, n], 13: [n] },
  }));
  assert.equal(aggregate(2, rows).value, 3);
  assert.equal(aggregate(5, rows).value, 50);
  assert.equal(aggregate(13, rows).value, 3);
});

test("channel inputs reconcile to every headline rate", () => {
  for (const id of [1, 4, 5, 6, 8]) {
    const { now, channels } = summarize(id, days, []);
    assert.equal(channels.length, 5);
    for (const key of ["a", "b"])
      assert.equal(
        channels.reduce((sum, c) => sum + c[key], 0),
        now[key],
      );
  }
});
