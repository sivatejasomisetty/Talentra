import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { previewData, validateOverview } from "./app/data.js";

validateOverview(previewData);
for (const changes of [
  { unique_joined_applicants: previewData.metrics.joined + 1 },
  { unique_applicants: previewData.metrics.unique_joined_applicants - 1 },
  { unique_joined_applicants: 0 },
  { unique_applicants: previewData.metrics.applications },
]) {
  const sample = structuredClone(previewData);
  Object.assign(sample.metrics, changes);
  assert.throws(() => validateOverview(sample), /inconsistent totals/);
}
const data = JSON.parse(readFileSync(new URL("./app/benchmark/results.json", import.meta.url)));
const statuses = new Map();
for (const [, , status, count] of data.cells) {
  assert(Number.isSafeInteger(count) && count > 0);
  statuses.set(status, (statuses.get(status) || 0) + count);
}
assert.equal([...statuses.values()].reduce((a,b) => a+b, 0), data.total);
assert(data.audit.applicants <= Math.min(data.total, data.audit.profiles));
console.log(Object.fromEntries(statuses), data.audit);

import { scenario } from "./app/benchmark/scenario.mjs";
const demo = scenario(data.at);
const groups = new Map();
for (const [day, source, status, n] of demo.cells) {
  assert(Number.isSafeInteger(n) && n > 0);
  const key = day + source;
  const row = groups.get(key) || { total: 0, joined: 0 };
  row.total += n;
  if (status === "joined") row.joined += n;
  groups.set(key,row);
}
const funnel = [0,0,0,0,0,0];
for (const [day,source,counts] of demo.cohorts) {
  assert.deepEqual(groups.get(day+source), {total:counts[0],joined:counts[5]});
  counts.forEach((n,i) => {
    assert(n >= 0 && (!i || n <= counts[i-1]));
    funnel[i] += n;
  });
}
assert.equal(funnel[0],demo.total);
console.log(groups.size, "cohorts verified", funnel);
