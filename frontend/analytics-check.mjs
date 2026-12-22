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
