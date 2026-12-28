import { matchesArchive } from "../studio/aggregate.mjs";

const count = (n) => Number.isSafeInteger(n) && n >= 0;
export function saved(snapshot, archive) {
  const matched = matchesArchive(snapshot, archive);
  const jobs = {};
  if (matched) {
    for (const [family, , , n] of archive.jobs)
      jobs[family] = (jobs[family] || 0) + n;
  } else jobs["All jobs"] = snapshot.jobs;
  const cells = matched
    ? archive.rows.map(([month, family, , , source, status, n]) => [
        month,
        source,
        status,
        n,
        family,
      ])
    : snapshot.cells;
  const byMonth = new Map();
  for (const [date, source, status, n, family = "All jobs"] of cells) {
    const month = date.slice(0, 7),
      key = [family, month, source].join("|");
    const row = byMonth.get(key) || [family, month, source, 0, 0, 0, 0];
    row[3] += n;
    if (status === "joined") row[4] += n;
    if (status === "applied") row[5] += n;
    if (status === "rejected") row[6] += n;
    byMonth.set(key, row);
  }
  return {
    captured: snapshot.at,
    market: {
      jobs,
      rows: [...byMonth.values()],
    },
    audit: {
      ...snapshot.audit,
      applications: snapshot.total,
      jobs: snapshot.jobs,
    },
    plans: {},
    checks: {},
  };
}
export function project(raw, snapshot, archive) {
  const base = saved(snapshot, archive);
  if (!raw || !/^\d{8}T\d{6}Z$/.test(raw.run)) return base;
  const checks = Object.fromEntries(
    Object.entries(raw.checks || {}).filter(
      ([name, status]) =>
        /^[a-zA-Z _]{1,40}$/.test(name) &&
        /^(pass|failed [A-Za-z0-9_]+)$/.test(status),
    ),
  );
  const modules = Object.entries(raw.modules || {}).filter(
    ([name, n]) => /^[a-zA-Z ]{1,40}$/.test(name) && count(n),
  );
  const local = { run: raw.run, checks, modules };
  if (!raw.market || checks["Benchmark reconciliation"] !== "pass")
    return { ...base, ...local };
  const { jobs, rows } = raw.market;
  const audit = Object.fromEntries(
    [
      "jobs",
      "applications",
      "applicants",
      "profiles",
      "broken",
      "missing",
      "unassigned",
    ].map((k) => [k, raw.audit[k]]),
  );
  const seen = new Set();
  if (
    !Object.values(audit).every(count) ||
    !audit.jobs ||
    audit.missing > audit.applications ||
    audit.broken > audit.applications ||
    audit.unassigned > audit.jobs ||
    audit.applicants > Math.min(audit.profiles, audit.applications) ||
    !Array.isArray(rows) ||
    !rows.every(Array.isArray) ||
    !Number.isFinite(Date.parse(raw.captured)) ||
    !count(raw.bytes) ||
    !Object.entries(jobs).every(
      ([name, n]) =>
        [
          "Software",
          "Data",
          "Operations",
          "Frontend",
          "Other",
          "Cloud",
        ].includes(name) &&
        count(n) &&
        n > 0,
    ) ||
    Object.values(jobs).reduce((a, b) => a + b, 0) !== audit.jobs ||
    !rows.every((r) => {
      const [family, month, source, n, j, a, rejected] = r;
      const key = JSON.stringify(r.slice(0, 3));
      if (seen.has(key)) return false;
      seen.add(key);
      return (
        r.length === 7 &&
        Object.hasOwn(jobs, family) &&
        /^\d{4}-(0[1-9]|1[012])$/.test(month) &&
        /^[a-z_]{1,40}$/.test(source) &&
        r.slice(3).every(count) &&
        n >= j + a + rejected
      );
    }) ||
    rows.reduce((s, r) => s + r[3], 0) !== audit.applications
  )
    throw Error("Invalid report");
  const plans = {};
  for (const [key, p] of Object.entries(raw.plans || {})) {
    if (
      !/^Q(0[1-9]|1[0-2])$/.test(key) ||
      !count(p.rows) ||
      ![p.p50, p.p95, p.p99].every(Number.isFinite) ||
      p.p50 < 0 ||
      p.p50 > p.p95 ||
      p.p95 > p.p99
    )
      throw Error("Invalid plan");
    plans[key] = { rows: p.rows, p50: p.p50, p95: p.p95, p99: p.p99 };
  }
  return {
    ...local,
    captured: new Date(raw.captured).toISOString(),
    market: { jobs, rows },
    audit,
    plans,
    bytes: raw.bytes,
    fresh: true,
  };
}
