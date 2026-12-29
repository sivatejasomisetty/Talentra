import { readFileSync, existsSync, writeFileSync, renameSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { createHash } from "node:crypto";

// Pin the three extracts together. Never deploy a partial or mixed edition.
const edition = createHash("sha256");
for (const name of ["market", "industry-periods", "cities"]) {
  const raw = readFileSync(new URL("./app/" + name + ".json", import.meta.url), "utf8");
  edition.update(raw.replaceAll("\r\n", "\n"));
}
if (edition.digest("hex") !== "d0763352632c5752bc8ee7ee82299c5b2056d47482300da78fe6646962d5692e")
  throw Error("Unverified market edition. Check all three files with scripts/market_extract.py.");
const file = (name) =>
  fileURLToPath(
    new URL("../benchmarks/local-" + name + ".json", import.meta.url),
  );
const output = fileURLToPath(
  new URL("./app/benchmark/results.json", import.meta.url),
);
const dateKey = (ms) => new Date(ms).toISOString().slice(0, 10);
const day = 86400000;
const total = (rows) => rows.reduce((n, r) => n + r[3], 0);
const validCount = (n) => Number.isSafeInteger(n) && n >= 0;

function validate(data) {
  if (
    data.kind !== "talentra-scale-v1" ||
    !Number.isFinite(Date.parse(data.at)) ||
    !validCount(data.jobs) ||
    !validCount(data.total) ||
    !Array.isArray(data.cells) ||
    (data.total > 0 && !data.jobs) ||
    data.cells.length > 50000
  )
    throw Error();
  const seen = new Set();
  for (const row of data.cells) {
    if (!Array.isArray(row) || row.length !== 4) throw Error();
    const [date, source, status, n] = row;
    const key = [date, source, status].join("|");
    if (
      typeof date !== "string" ||
      dateKey(date) !== date ||
      date > dateKey(data.at) ||
      ![source, status].every(
        (s) => typeof s === "string" && /^[a-z0-9_]{1,48}$/.test(s),
      ) ||
      !validCount(n) ||
      !n ||
      seen.has(key)
    )
      throw Error();
    seen.add(key);
  }
  if (total(data.cells) !== data.total) throw Error();
}

function combine(files) {
  const pulse = files.find((f) => f.kind === "talentra-scale-v1");
  validate(pulse);
  const data = { ...pulse, audit: null, timings: null };
  for (const f of files) {
    if (f === pulse) continue;
    if (f.audit && !data.audit) {
      if (
        f.checked !== data.at ||
        f.source !== "talentra_bench" ||
        f.audit.applications !== data.total ||
        f.audit.jobs !== data.jobs ||
        !["profiles", "applicants", "unassigned", "broken", "missing"].every(
          (k) => validCount(f.audit[k]),
        ) ||
        f.audit.applicants > data.total ||
        f.audit.applicants > f.audit.profiles ||
        Boolean(f.audit.applicants) !== Boolean(data.total) ||
        f.audit.missing > data.total ||
        f.audit.broken > data.total ||
        f.audit.unassigned > data.jobs
      )
        throw Error();
      data.audit = f.audit;
    } else if (f.queries && !data.timings) {
      if (
        f.snapshot !== data.at ||
        !validCount(f.runs) ||
        f.runs < 5 ||
        f.runs > 100 ||
        !Array.isArray(f.queries) ||
        f.queries.length > 12 ||
        !f.queries.length
      )
        throw Error();
      for (const [i, q] of f.queries.entries()) {
        if (
          typeof q.label !== "string" ||
          !q.label.startsWith("Q" + String(i + 1).padStart(2, "0") + ":") ||
          !Array.isArray(q.execution_ms) ||
          q.execution_ms.length !== f.runs ||
          !q.execution_ms.every((n) => Number.isFinite(n) && n >= 0)
        )
          throw Error();
        const sorted = q.execution_ms.slice().sort((a, b) => a - b);
        for (const p of [50, 95, 99]) {
          const pos = ((sorted.length - 1) * p) / 100,
            lo = Math.floor(pos);
          const v =
            sorted[lo] + (sorted[Math.ceil(pos)] - sorted[lo]) * (pos - lo);
          if (
            !Number.isFinite(q["p" + p]) ||
            q["p" + p] < 0 ||
            Math.abs(v - q["p" + p]) > 0.00051
          )
            throw Error();
        }
      }
      data.timings = f;
    } else throw Error();
  }
  return data;
}

const names = ["pulse", "audit", "timings"];
if (names.some((n) => existsSync(file(n)))) {
  const data = combine(
    names.map((n) => JSON.parse(readFileSync(file(n), "utf8"))),
  );
  const namesOfQueries = [
    "Published job search",
    "Candidate text search",
    "Application history",
    "Employer pipeline",
    "Recruiter job counts",
    "Campus visibility",
    "Consultant engagements",
    "Gig availability",
    "Wallet entries",
    "Outbox polling",
    "Duplicate names",
    "Profile access history",
  ];
  if (
    data.timings.queries.length !== 12 ||
    !data.audit ||
    data.timings.warmups !== 1
  )
    throw Error("Incomplete evidence");
  const { profiles, applicants, missing, broken, unassigned } = data.audit;
  const queries = data.timings.queries.map(({ p50, p95, p99 }, i) => ({
    label: namesOfQueries[i],
    p50,
    p95,
    p99,
  }));
  const safe = {
    at: new Date(data.at).toISOString(),
    total: data.total,
    jobs: data.jobs,
    cells: data.cells,
    audit: { profiles, applicants, missing, broken, unassigned },
    timings: { runs: data.timings.runs, queries },
  };
  writeFileSync(output + ".tmp", JSON.stringify(safe));
  renameSync(output + ".tmp", output);
  console.log("Verified benchmark aggregates", safe.total, safe.at);
} else {
  if (!existsSync(output)) throw Error("Missing benchmark release");
  // Deployment builds have the reviewed aggregate release but no local captures.
  const release = JSON.parse(readFileSync(output, "utf8"));
  validate({ ...release, kind: "talentra-scale-v1" });
  const { audit, timings } = release;
  if (
    !audit ||
    !["profiles", "applicants", "missing", "broken", "unassigned"].every(
      (key) => validCount(audit[key]),
    ) ||
    audit.applicants > Math.min(release.total, audit.profiles) ||
    Boolean(audit.applicants) !== Boolean(release.total) ||
    Math.max(audit.missing, audit.broken) > release.total ||
    audit.unassigned > release.jobs
  ) throw Error("Invalid benchmark audit totals");
  if (
    !validCount(timings?.runs) || timings.runs < 5 || timings.runs > 100 ||
    !Array.isArray(timings.queries) || timings.queries.length !== 12 ||
    timings.queries.some((q) => !q || typeof q.label !== "string" ||
      !q.label.trim() || ![q.p50, q.p95, q.p99].every(Number.isFinite) ||
      q.p50 < 0 || q.p50 > q.p95 || q.p95 > q.p99)
  ) throw Error("Invalid benchmark timing summary");
  console.log("Verified saved benchmark", release.total, release.at);
}
