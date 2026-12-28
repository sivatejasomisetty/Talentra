export const actions = {
  applied: ["screening", "shortlisted", "rejected"],
  screening: ["shortlisted", "interview", "rejected"],
  shortlisted: ["interview", "rejected"],
  interview: ["offered", "rejected"],
  offered: ["joined", "rejected"],
};

export const stages = [
  "applied",
  "screening",
  "shortlisted",
  "interview",
  "offered",
  "joined",
  "rejected",
  "withdrawn",
];
const count = (n) => Number.isSafeInteger(n) && n >= 0;
const week = 168 * 3600000;

export function validateQueue(data, job, tenant, focus, offset) {
  const reject = () => {
    throw new Error("queue");
  };
  const at = Date.parse(data?.as_of);
  if (
    data?.tenant_id !== tenant ||
    data?.job_id !== job ||
    data?.focus !== focus ||
    data?.page_offset !== offset ||
    !Number.isFinite(at) ||
    !count(data.total) ||
    !count(data.aged) ||
    !data.counts ||
    typeof data.counts !== "object" ||
    Array.isArray(data.counts) ||
    !Array.isArray(data.items) ||
    ![...stages, "all", "aged"].includes(focus)
  )
    reject();
  const entries = Object.entries(data.counts);
  if (
    entries.some(([stage, n]) => !stages.includes(stage) || !count(n)) ||
    entries.reduce((sum, [, n]) => sum + n, 0) !== data.total ||
    data.aged > (data.counts.applied ?? 0)
  )
    reject();
  const selected =
    focus === "all"
      ? data.total
      : focus === "aged"
        ? data.aged
        : (data.counts[focus] ?? 0);
  if (data.items.length !== Math.min(25, Math.max(0, selected - offset)))
    reject();
  const ids = new Set(),
    observed = {};
  let aged = 0,
    recent = 0;
  for (const row of data.items) {
    const submitted = Date.parse(row?.submitted_at);
    if (
      !row?.id ||
      typeof row.id !== "string" ||
      ids.has(row.id) ||
      !Number.isFinite(submitted) ||
      submitted > at ||
      !stages.includes(row.stage) ||
      !count(row.row_version) ||
      (focus !== "all" && row.stage !== (focus === "aged" ? "applied" : focus))
    )
      reject();
    ids.add(row.id);
    observed[row.stage] = (observed[row.stage] ?? 0) + 1;
    if (observed[row.stage] > (data.counts[row.stage] ?? 0)) reject();
    // PostgreSQL timestamps can be more precise than JavaScript dates.
    if (row.stage === "applied" && at - submitted > week) aged++;
    if (row.stage === "applied" && at - submitted < week) recent++;
    if (focus === "aged" && at - submitted < week) reject();
  }
  if (aged > data.aged || data.aged + recent > (data.counts.applied ?? 0))
    reject();
  return { ...data, selected };
}
