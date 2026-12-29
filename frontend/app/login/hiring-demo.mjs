import { actions, validateQueue } from "../queue.mjs";

const asOf = "2026-12-22T10:00:00Z";
const hour = 3600000;
const ago = (hours) => new Date(Date.parse(asOf) - hours * hour).toISOString();

// Expand the original two sample totals into anonymous records. Each job owns
// its own applications and the candidate sees only the linked record.
function vacancy(id, title, positions, mix, ageDays, joinAges) {
  const rows = Object.entries(mix).flatMap(([stage, n]) =>
    Array.from({ length: n }, () => stage),
  );
  let nextJoin = 0;
  const applications = rows.map((stage, i) => ({
    id: id + "-" + String(i + 1).padStart(3, "0"),
    stage,
    row_version: 1,
    joined_at: stage === "joined" ? ago(joinAges[nextJoin++]) : null,
    submitted_at: new Date(
      Date.parse(asOf) -
        ((stage === "applied" ? 1 : stage === "joined" ? 420 : 72) +
          ((i * 137) % 576)) *
          hour,
    ).toISOString(),
  }));
  return {
    id,
    title,
    positions,
    published_at: ago(ageDays * 24),
    applications,
  };
}
export const initialHiring = [
  vacancy(
    "FE",
    "Frontend engineer",
    4,
    {
      interview: 9,
      applied: 32,
      screening: 20,
      shortlisted: 14,
      offered: 5,
      joined: 3,
      rejected: 40,
      withdrawn: 5,
    },
    31,
    [72, 120, 168],
  ),
  vacancy(
    "DA",
    "Data analyst",
    2,
    {
      applied: 29,
      screening: 11,
      shortlisted: 8,
      interview: 5,
      offered: 3,
      joined: 1,
      rejected: 25,
      withdrawn: 4,
    },
    29,
    [384],
  ),
];
export const personalId = "FE-001";
export function samplePostings(jobs) {
  return jobs.map((job) => ({
    reference: job.id,
    title: job.title,
    positions: job.positions,
    applications: job.applications.length,
    joined: job.applications.filter((row) => row.stage === "joined").length,
  }));
}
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
              : {
                  ...r,
                  stage: event.stage,
                  row_version: r.row_version + 1,
                  joined_at: event.stage === "joined" ? asOf : r.joined_at,
                },
          ),
        },
  );
}
export function sampleSpeed(jobs) {
  const timings = jobs.map((job) => {
    const published = Date.parse(job.published_at);
    const hours = (time) => (Date.parse(time) - published) / hour;
    const first = (key) =>
      Math.min(
        ...job.applications.filter((a) => a[key]).map((a) => hours(a[key])),
      );
    return {
      age: hours(asOf),
      applied: first("submitted_at"),
      joined: first("joined_at"),
    };
  });
  function median(key) {
    const times = timings
      .map((t) => t[key])
      .filter(Number.isFinite)
      .sort((a, b) => a - b);
    const half = times.length / 2;
    return times.length
      ? (times[Math.floor(half)] + times[Math.ceil(half) - 1]) / 2
      : null;
  }
  return {
    postings: {
      posted_jobs: jobs.length,
      jobs_with_applications: timings.filter((t) => Number.isFinite(t.applied))
        .length,
    },
    speed: {
      joined_jobs: timings.filter((t) => Number.isFinite(t.joined)).length,
      median_application_hours: median("applied"),
      median_join_hours: median("joined"),
      milestones: [7, 14, 30, 60].map((day) => {
        const eligible = timings.filter((t) => t.age >= 24 * day);
        return {
          day,
          eligible: eligible.length,
          applied: eligible.filter((t) => t.applied <= 24 * day).length,
          joined: eligible.filter((t) => t.joined <= 24 * day).length,
        };
      }),
    },
  };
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
