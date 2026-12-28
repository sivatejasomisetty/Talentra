import { actions, validateQueue } from "../queue.mjs";

const asOf = "2026-12-22T10:00:00Z";
const hour = 3600000;

// Expand the original two sample totals into anonymous records. Each job owns
// its own applications and the candidate sees only the linked record.
function vacancy(id, title, positions, mix) {
  const rows = Object.entries(mix).flatMap(([stage, n]) =>
    Array.from({ length: n }, () => stage),
  );
  const applications = rows.map((stage, i) => ({
    id: id + "-" + String(i + 1).padStart(3, "0"),
    stage,
    row_version: 1,
    submitted_at: new Date(
      Date.parse(asOf) -
        ((stage === "applied" ? 1 : stage === "joined" ? 420 : 72) +
          ((i * 137) % 576)) *
          hour,
    ).toISOString(),
  }));
  return { id, title, positions, applications };
}
export const initialHiring = [
  vacancy("FE", "Frontend engineer", 4, {
    interview: 9,
    applied: 32,
    screening: 20,
    shortlisted: 14,
    offered: 5,
    joined: 3,
    rejected: 40,
    withdrawn: 5,
  }),
  vacancy("DA", "Data analyst", 2, {
    applied: 29,
    screening: 11,
    shortlisted: 8,
    interview: 5,
    offered: 3,
    joined: 1,
    rejected: 25,
    withdrawn: 4,
  }),
];
export const personalId = "FE-001";
export function remaining(job) {
  return (
    job.positions -
    job.applications.filter((row) => row.stage === "joined").length
  );
}
export function changeHiring(jobs, event) {
  if (event.type === "reset") return initialHiring;
  const job = jobs.find((j) => j.id === event.job);
  const row = job?.applications.find((r) => r.id === event.id);
  if (!row || row.row_version !== event.version || !actions[row.stage])
    return jobs;
  if (event.type === "withdraw") {
    if (row.id !== personalId || event.stage !== "withdrawn") return jobs;
  } else if (
    event.type !== "review" ||
    !actions[row.stage].includes(event.stage) ||
    (event.stage === "joined" && remaining(job) <= 0)
  )
    return jobs;
  return jobs.map((j) =>
    j !== job
      ? j
      : {
          ...j,
          applications: j.applications.map((r) =>
            r !== row
              ? r
              : { ...r, stage: event.stage, row_version: r.row_version + 1 },
          ),
        },
  );
}
export function sampleQueue(job, focus, offset) {
  const counts = {};
  const aged = (row) =>
    row.stage === "applied" &&
    Date.parse(asOf) - Date.parse(row.submitted_at) >= 168 * hour;
  for (const { stage } of job.applications)
    counts[stage] = (counts[stage] ?? 0) + 1;
  const selected = job.applications
    .filter(
      (r) =>
        focus === "all" || r.stage === focus || (focus === "aged" && aged(r)),
    )
    .sort(
      (a, b) =>
        b.submitted_at.localeCompare(a.submitted_at) ||
        a.id.localeCompare(b.id),
    );
  return validateQueue(
    {
      job_id: job.id,
      tenant_id: "sample",
      focus,
      page_offset: offset,
      as_of: asOf,
      total: job.applications.length,
      counts,
      aged: job.applications.filter(aged).length,
      items: selected.slice(offset, offset + 25),
    },
    job.id,
    "sample",
    focus,
    offset,
  );
}
