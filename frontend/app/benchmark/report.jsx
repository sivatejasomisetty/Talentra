"use client";
import { scenario } from "./scenario.mjs";
import ReportHeader from "../report-header";
import MonthlyOutcomes from "../monthly-outcomes.jsx";
import SourceComparison from "../source-comparison.jsx";
import { bySource as sourceTotals } from "../source-metrics.mjs";
import snapshot from "./results.json";
import { Mix, Share } from "../visuals";
import { useState, useEffect } from "react";

const demo = scenario(snapshot.at);
const number = (n) => n.toLocaleString("en-US");
const dateKey = (ms) => new Date(ms).toISOString().slice(0, 10);
const day = 86400000;
const total = (rows) => rows.reduce((n, r) => n + r[3], 0);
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
        Select a source or status to filter the other charts.
      </p>
      {!sum && <p>No applications for this selection.</p>}
      {index === 1 && sum > 0 && (
        <Mix
          label={title}
          rows={group(rows, index)}
          selected={selected}
          onSelect={set}
        />
      )}
      {index !== 1 &&
        group(rows, index).map(([label, n]) => (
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
  const [month, focus] = useState("");
  const [days, period] = useState(0),
    [source, channel] = useState(""),
    [status, stage] = useState("");
  useEffect(() => {
    const params = new URLSearchParams(location.search);
    const requested = Number(params.get("days"));
    const span = [30, 90].includes(requested) ? requested : 0;
    if (span) period(span);
    const firstDay = span ? dateKey(Date.parse(dateKey(data.at)) - (span - 1) * day) : "";
    for (const [name, index, apply] of [
      ["source", 1, channel],
      ["status", 2, stage],
    ]) {
      const value = params.get(name);
      if (data.cells.some((r) => r[index] === value)) apply(value);
    }
    const key = params.get("month");
    if (
      key &&
      /^\d{4}-\d{2}$/.test(key) &&
      data.cells.some((r) => r[0] >= firstDay && r[0].startsWith(key))
    )
      focus(key);
  }, [data]);
  const params = new URLSearchParams();
  for (const [key, value] of Object.entries({ days, month, source, status }))
    if (value) params.set(key, value);
  const end = Date.parse(dateKey(data.at));
  const start = days
    ? end - (days - 1) * day
    : Date.parse(data.cells[0]?.[0] || dateKey(data.at));
  const cutoff = dateKey(start);
  const rows = data.cells.filter((r) => !days || r[0] >= cutoff);
  const bySource = rows.filter((r) => !source || r[1] === source);
  const byStatus = rows.filter((r) => !status || r[2] === status);
  const selected = bySource.filter((r) => !status || r[2] === status);
  const filtered = month
    ? selected.filter((r) => r[0].startsWith(month))
    : selected;
  const n = total(filtered);
  const inMonth = (rs) =>
    month ? rs.filter((r) => r[0].startsWith(month)) : rs;
  const cohort = inMonth(bySource);
  const submissions = total(cohort);
  const joined = total(cohort.filter((r) => r[2] === "joined"));
  const reached = [0,0,0,0,0,0];
  if (data.simulated) {
    for (const [date, key, counts] of data.cohorts) {
      if (date < cutoff || (month && !date.startsWith(month)) || (source && key !== source)) continue;
      counts.forEach((count,i) => { reached[i] += count; });
    }
  }
  const monthly = new Map();
  for (const [date, , , count] of selected) {
    const month = date.slice(0, 7);
    monthly.set(month, (monthly.get(month) || 0) + count);
  }
  const months = [...new Set(rows.map((r) => r[0].slice(0, 7)))]
    .sort()
    .map((m) => [m, monthly.get(m) || 0]);
  const label = (m) =>
    new Date(m + "-01T00:00:00Z").toLocaleDateString("en-US", {
      month: "short",
      year: "2-digit",
      timeZone: "UTC",
    });
  const max = Math.max(1, ...monthly.values());
  const clear = () => {
    focus("");
    stage("");
    channel("");
  };
  return (
    <>
      <div className="dataset">
        <span>{data.simulated ? "Illustrative hiring data · 365 days" : "Measured PostgreSQL load test · uniform seed"}</span>
        <a href={data.simulated ? "/benchmark" : "/simulation"}>{data.simulated ? "View database benchmark →" : "Explore hiring simulation →"}</a>
      </div>
      <div className="tools">
        <h1>
          Hiring <em>pulse.</em>
        </h1>
        <Share path={(data.simulated ? "/simulation" : "/benchmark") + (params.size ? "?" + params : "")} />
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
            {month ? label(month) : "Selected period"} · {number(joined)} of{" "}
            {number(submissions)} applications marked joined
          </p>
          <p className="caption" data-testid="joined-rate">
            {submissions
              ? ((100 * joined) / submissions).toFixed(2) +
                "% joined across all statuses for this source and period."
              : "No matching submissions."}
          </p>
        </div>
        <div className="plot">
          <div className="kicker">Applications by submission month</div>
          <div className="months">
            {months.map(([key, count], i) => (
              <button
                key={key}
                title={label(key) + " · " + number(count)}
                aria-description={label(key) + " · " + number(count) + " applications"}
                aria-pressed={key === month}
                onClick={() => focus(key === month ? "" : key)}
              >
                <span>
                  {count >= 1000 ? (count / 1000).toFixed(1) + "k" : count}
                </span>
                <i style={{ height: (count * 82) / max + "%" }} />
                <small>
                  {label(key).split(" ")[0]}
                  {i === 0 || key.endsWith("-01") ? " ’" + key.slice(2, 4) : ""}
                </small>
              </button>
            ))}
          </div>
          <div className="caption">
            Select a month to filter both breakdowns. Select it again to clear.
          </div>
        </div>
      </section>
      {data.simulated && (
        <MonthlyOutcomes
          rows={bySource.map(([date, , state, value]) => ({
            month: date.slice(0, 7), value, joined: state === "joined" ? value : 0,
          }))}
          snapshot={data.at}
          span={cutoff}
          source={(source || "All sources") + " · All statuses"}
          selected={month}
          onSelect={focus}
        />
      )}
      {data.simulated ? (
        <section className="flow">
          <h2>How far applications progressed</h2>
          <p className="caption">Simulated milestones for the selected dates and source, across all current statuses. Each application counts once per milestone reached.</p>
          <div className="journey">
            {["Submitted", "Screened", "Shortlisted", "Interviewed", "Offered", "Joined"].map((name,i) => (
              <div key={name}>
                <span>{name}</span>
                <strong>{number(reached[i])}</strong>
                <div><i style={{width: 100 * reached[i] / (reached[0] || 1) + "%"}} /></div>
                <small>{i === 0 ? "Starting cohort" : reached[i-1] ? (100 * reached[i] / reached[i-1]).toFixed(1) + "% of previous" : "No prior stage"}</small>
              </div>
            ))}
          </div>
        </section>
      ) : <><div className="benchstats">
        {[
          [data.total, "Applications"],
          [data.audit.applicants, "Distinct applicants"],
          [data.jobs, "Jobs"],
          [data.audit.profiles, "Candidate profiles"],
        ].map(([value, title]) => (
          <div key={title}>
            <div className="kicker">{title}</div>
            <strong>{number(value)}</strong>
          </div>
        ))}
      </div>
      <p className="caption">
        Full snapshot · {number(data.total)} of 5,000,000 target applications ·{" "}
        {((100 * data.total) / 5000000).toFixed(1)}% loaded
      </p>
      </>}
      <div className="grid charts">
        <Breakdown
          title="Current status"
          rows={inMonth(bySource)}
          index={2}
          selected={status}
          set={stage}
          color="#5146cf"
        />
        <Breakdown
          title="Application source"
          rows={inMonth(byStatus)}
          index={1}
          selected={source}
          set={channel}
          color="#ed5929"
        />
      </div>
      {data.simulated && (
        <SourceComparison
          rows={sourceTotals(inMonth(rows))}
          selected={source}
          onSelect={channel}
          simulation
        />
      )}
      <p className="caption">
        {data.simulated ? "Illustrative model using weekday demand, campus seasons, channel mix and time since submission. Recent applications have had less time to progress. No customer records." : <>Dates are synthetic submission dates. The generator assigns every joined
        application to campus, so these figures cannot establish channel
        effectiveness.</>}
      </p>
    </>
  );
}

function Evidence({ data, view }) {
  const [percentile, choose] = useState("p95");
  const audit = data.audit,
    timings = data.timings;
  const rows =
    timings?.queries.slice().sort((a, b) => b[percentile] - a[percentile]) ||
    [];
  const peak = rows[0]?.[percentile] || 1;
  return (
    <>
      {view === "Integrity" && audit && (
        <section className="chart-card">
          <div className="tools">
            <h2>
              Snapshot <em>integrity.</em>
            </h2>
          </div>
          <p>Full benchmark snapshot · checks cover the saved data only.</p>
          <div className="grid metrics">
            {[
              ["Profiles", audit.profiles],
              ["Applications", data.total],
              ["Distinct applicants", audit.applicants],
              ["Jobs", data.jobs],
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
      {view === "Performance" && timings && (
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
          <p className="slowest">
            {rows[0].label} · {number(rows[0][percentile] / 1000)} s at{" "}
            {percentile}
          </p>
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

export default function Benchmark({ simulate = false }) {
  const [view, setView] = useState("Overview");
  function select(next){
    setView(next);
    const url=new URL(location.href);
    if(next==="Overview") url.searchParams.delete("tab");
    else url.searchParams.set("tab",next);
    history.replaceState(null,"",url);
  }
  useEffect(() => {
    const tab = new URLSearchParams(location.search).get("tab");
    if (!simulate && ["Performance", "Integrity"].includes(tab)) setView(tab);
  }, [simulate]);
  return (
    <main className="shell bench">
      <ReportHeader view={view} select={select} simulate={simulate && view==="Overview"} at={snapshot.at} />
      {!simulate && <nav className="tools checks" aria-label="Benchmark evidence">
        <span className="kicker">Technical checks</span>
        {["Integrity","Performance"].map(tab=><button key={tab} className="secondary" aria-pressed={view===tab} onClick={()=>select(view===tab?"Overview":tab)}>{tab}</button>)}
        <a href="/studio">Job families by source →</a>
      </nav>}
      <div hidden={view !== "Overview"}>
        <Report data={simulate ? demo : snapshot} />
      </div>
      {view !== "Overview" && <Share path={"/benchmark?tab=" + view} />}
      <Evidence data={snapshot} view={view} />
    </main>
  );
}
