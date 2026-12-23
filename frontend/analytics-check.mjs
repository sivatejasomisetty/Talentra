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

import { allocate } from "./app/studio/model.mjs";
const categories = allocate(demo.cells);
for (const month of new Set(demo.cells.map(r => r[0].slice(0,7)))) {
  const rows = categories.filter(r => r.month === month);
  const original = demo.cells.filter(r => r[0].startsWith(month));
  assert(rows.every(r => r.joined <= r.value));
  assert.equal(rows.reduce((n,r)=>n+r.value,0),original.reduce((n,r)=>n+r[3],0));
  assert.equal(rows.reduce((n,r)=>n+r.joined,0),original.reduce((n,r)=>n+(r[2]==='joined'?r[3]:0),0));
}
const invalid = structuredClone(previewData);
invalid.category_months[0].joined++;
assert.throws(()=>validateOverview(invalid), /Category totals/);

for (const mutate of [
  d => d.jobs_by_status[0].value--,
  d => d.jobs_by_city[0].value++,
  d => d.top_skills_in_demand[0].value = d.metrics.published_jobs + 1,
  d => d.applications_by_month[0].value--,
  d => d.applications_by_source[0].recent_joined = 1000,
  d => d.top_jobs_by_applications[0].joined = 68,
  d => d.metrics.unique_applicants = 0,
  d => d.jobs_by_status.push({...d.jobs_by_status[0]}),
]) {
  const sample=structuredClone(previewData);
  mutate(sample);
  assert.throws(()=>validateOverview(sample));
}
