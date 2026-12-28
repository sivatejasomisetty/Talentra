// Only the fields constructed here may leave the local Next server.
const count = (n) => Number.isSafeInteger(n) && n >= 0;
const duration = (n) => Number.isFinite(n) && n >= 0;
const percentiles = ["p50", "p95", "p99"];

function summarize(side) {
  if (
    !Array.isArray(side.samples) ||
    side.samples.length !== 5 ||
    !side.samples.every(duration)
  )
    throw Error();
  const ordered = [...side.samples].sort((a, b) => a - b);
  const result = {};
  for (const label of percentiles) {
    const position = (Number(label.slice(1)) * (ordered.length - 1)) / 100;
    const i = Math.floor(position),
      fraction = position - i;
    const computed = ordered[i] * (1 - fraction) + ordered[i + 1] * fraction;
    if (!duration(side[label]) || Math.abs(computed - side[label]) > 0.000001)
      throw Error();
    result[label] = side[label];
  }
  const buffers = {};
  for (const k of ["hits", "reads", "temp_reads", "temp_writes"]) {
    if (!count(side.buffers[k])) throw Error();
    buffers[k] = side.buffers[k];
  }
  return { ...result, buffers };
}

export function comparison(raw) {
  if (!raw) return null;
  if (raw.status === "running" || raw.status === "failed")
    return { status: raw.status };
  try {
    const {
      kind,
      same_counts,
      jobs,
      applications,
      rows,
      captured,
      baseline,
      candidate,
    } = raw.trial;
    if (
      raw.status !== "pass" ||
      kind !== "recruiter-paired-v1" ||
      same_counts !== true ||
      !count(jobs) ||
      !jobs ||
      !count(applications) ||
      !applications ||
      rows !== Math.min(50, jobs) ||
      typeof captured !== "string" ||
      !Number.isFinite(Date.parse(captured))
    )
      throw Error();
    return {
      status: "pass",
      captured: new Date(captured).toISOString(),
      jobs,
      applications,
      baseline: summarize(baseline),
      candidate: summarize(candidate),
    };
  } catch {
    return { status: "invalid" };
  }
}

export function historical(snapshot) {
  const timings = snapshot?.timings;
  const q = timings?.queries?.[4];
  if (
    q?.label !== "Recruiter job counts" ||
    !count(timings.runs) ||
    !timings.runs ||
    !percentiles.every((k) => duration(q[k])) ||
    q.p50 > q.p95 ||
    q.p95 > q.p99
  )
    return null;
  return {
    captured: snapshot.at,
    runs: timings.runs,
    baseline: { p50: q.p50, p95: q.p95, p99: q.p99 },
  };
}
