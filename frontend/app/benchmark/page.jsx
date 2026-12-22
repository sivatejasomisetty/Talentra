"use client";
import { useState } from "react";

const number = (n) => n.toLocaleString("en-US");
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

function group(rows, index) {
  const counts = new Map();
  for (const row of rows)
    counts.set(row[index], (counts.get(row[index]) || 0) + row[3]);
  return Array.from(counts).sort((a, b) => b[1] - a[1]);
}

function Breakdown({ title, rows, index, selected, set, color }) {
  const sum = total(rows);
  return (
    <article className="chart-card">
      <h2>{title}</h2>
      <p className="caption">
        Select a row to filter the other charts. Select again to clear.
      </p>
      {!sum && <p>No applications for this selection.</p>}
      {group(rows, index).map(([label, n]) => (
        <button
          key={label}
          className="comparison-row slice"
          aria-pressed={selected === label}
          onClick={() => set(selected === label ? "" : label)}
        >
          <span>{label.replaceAll("_", " ")}</span>
          <div>
            <i style={{ width: (100 * n) / sum + "%", background: color }} />
          </div>
          <span>
            {number(n)}
            <small>{((100 * n) / sum).toFixed(1)}%</small>
          </span>
        </button>
      ))}
    </article>
  );
}

function Report({ data }) {
  const [days, period] = useState(0),
    [source, channel] = useState(""),
    [status, stage] = useState("");
  const end = Date.parse(dateKey(data.at));
  const start = days
    ? end - (days - 1) * day
    : Date.parse(data.cells[0]?.[0] || dateKey(data.at));
  const rows = data.cells.filter((r) => !days || r[0] >= dateKey(start));
  const bySource = rows.filter((r) => !source || r[1] === source);
  const byStatus = rows.filter((r) => !status || r[2] === status);
  const selected = bySource.filter((r) => !status || r[2] === status);
  const n = total(selected);
  const monthly = new Map();
  for (const [date, , , count] of selected) {
    const month = date.slice(0, 7);
    monthly.set(month, (monthly.get(month) || 0) + count);
  }
  const months = [...monthly].sort(([a], [b]) => a.localeCompare(b));
  const max = Math.max(1, ...monthly.values());
  const clear = () => {
    stage("");
    channel("");
  };
  return (
    <>
      <div className="tools">
        <h2>
          Application <em>activity.</em>
        </h2>
        <select
          aria-label="Submission dates"
          value={days}
          onChange={(e) => {
            period(Number(e.target.value));
            clear();
          }}
        >
          <option value="0">All submission dates</option>
          <option value="90">Last 90 UTC days</option>
          <option value="30">Last 30 UTC days</option>
        </select>
        <button
          className="secondary"
          onClick={() => {
            period(0);
            clear();
          }}
        >
          Reset filters
        </button>
      </div>
      <section className="feature">
        <div aria-live="polite">
          <div className="kicker">
            {source || "All sources"} · {status || "All statuses"}
          </div>
          <strong id="headline">{number(n)}</strong>
          <p>
            Matching applications out of {number(data.total)} captured across{" "}
            {number(data.jobs)} benchmark jobs.
          </p>
          <p className="caption">
            {data.total < 5000000
              ? "Partial load"
              : data.total === 5000000
                ? "Target count reached · integrity audit pending"
                : "Above target · review counts"}{" "}
            · {number(data.total)} / 5,000,000
          </p>
        </div>
        <div className="plot">
          <h2>By submission month</h2>
          {months.length === 0 && <p>No applications in this selection.</p>}
          {months.map(([month, count]) => (
            <div className="comparison-row" key={month}>
              <span>{month}</span>
              <div>
                <i style={{ width: (100 * count) / max + "%" }} />
              </div>
              <output>{number(count)}</output>
            </div>
          ))}
        </div>
      </section>
      <div className="grid charts">
        <Breakdown
          title="Current status"
          rows={bySource}
          index={2}
          selected={status}
          set={stage}
          color="#5146cf"
        />
        <Breakdown
          title="Application source"
          rows={byStatus}
          index={1}
          selected={source}
          set={channel}
          color="#ed5929"
        />
      </div>
      <p className="caption">
        Snapshot taken {new Date(data.at).toLocaleString()}. Dates are synthetic
        submission dates. The generator assigns every joined application to
        campus, so these figures cannot establish channel effectiveness.
      </p>
    </>
  );
}

function Evidence({ data }) {
  const [percentile, choose] = useState("p95");
  const audit = data.audit,
    timings = data.timings;
  const rows =
    timings?.queries.slice().sort((a, b) => b[percentile] - a[percentile]) ||
    [];
  const peak = rows[0]?.[percentile] || 1;
  return (
    <>
      {audit && (
        <section className="chart-card">
          <div className="tools">
            <h2>
              Snapshot <em>integrity.</em>
            </h2>
          </div>
          <p>Full capture · independent of the chart filters above</p>
          <div className="grid metrics">
            {[
              ["Profiles", audit.profiles],
              ["Distinct applicants", audit.applicants],
              ["Jobs without a team", audit.unassigned],
              ["Invalid links", audit.broken],
              ["Missing history", audit.missing],
            ].map(([label, n]) => (
              <div className="metric-card" key={label}>
                <div className="kicker">{label}</div>
                <div className="metric-value">{number(n)}</div>
              </div>
            ))}
          </div>
        </section>
      )}
      {timings && (
        <section className="chart-card">
          <div className="tools">
            <h2>
              Query <em>timings.</em>
            </h2>
            <select
              aria-label="Execution percentile"
              value={percentile}
              onChange={(e) => choose(e.target.value)}
            >
              {["p50", "p95", "p99"].map((k) => (
                <option key={k}>{k}</option>
              ))}
            </select>
          </div>
          <p>
            {rows.length} of 12 queries · {timings.runs} measured runs after one
            warm-up · database execution only
          </p>
          {timings.runs < 100 && (
            <p className="caption">
              Small sample. High percentiles are estimates near the slowest
              observation.
            </p>
          )}
          {rows.map((r) => (
            <div key={r.label}>
              <p>{r.label}</p>
              <div className="comparison-row">
                <span>{percentile}</span>
                <div>
                  <i style={{ width: (100 * r[percentile]) / peak + "%" }} />
                </div>
                <output>{number(r[percentile])} ms</output>
              </div>
            </div>
          ))}
        </section>
      )}
    </>
  );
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

export default function Benchmark() {
  const [snapshot, set] = useState(null),
    [message, say] = useState("");
  async function read(e) {
    const files = Array.from(e.target.files);
    if (!files.length) return;
    e.target.value = "";
    set(null);
    say("Reading capture…");
    try {
      if (files.length > 3 || files.some((f) => f.size > 4000000))
        throw Error();
      const data = combine(
        await Promise.all(files.map(async (f) => JSON.parse(await f.text()))),
      );
      set(data);
      say("");
    } catch {
      say(
        "This capture is invalid or the totals disagree. Select a fresh local-pulse.json.",
      );
    }
  }
  return (
    <main className="shell">
      <header className="topbar">
        <a className="wordmark" href="/">
          talentra
        </a>
        <span className="report-badge demo">Synthetic benchmark</span>
      </header>
      <div className="titleline">
        <h1>
          Benchmark <em>report.</em>
        </h1>
      </div>
      <p className="intro">
        Explore a PostgreSQL snapshot on this device. The file stays in your
        browser.
      </p>
      <div className="tools">
        <label htmlFor="capture">
          Open local-pulse.json with optional matching audit and timing files
        </label>
        <input
          type="file"
          multiple
          id="capture"
          accept=".json"
          onChange={read}
        />
      </div>
      <div role="status">{message}</div>
      {snapshot ? (
        <>
          <Report data={snapshot} />
          <Evidence data={snapshot} />
        </>
      ) : (
        <p>
          Choose an aggregate capture to see applications by source, current
          status and submission month.
        </p>
      )}
    </main>
  );
}
