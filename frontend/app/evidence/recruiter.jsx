"use client";
import { useState } from "react";

const number = (n) => n.toLocaleString("en-US", { maximumFractionDigits: 3 });
const time = (n) =>
  n >= 1000 ? (n / 1000).toFixed(3) + " s" : number(n) + " ms";
const issues = {
  running: "The local comparison started. Refresh after the command finishes.",
  invalid: "The local result failed validation. No comparison is shown.",
  failed:
    "The local comparison failed. Check the operator console before retrying.",
};

export default function Recruiter({ trial, history }) {
  const [metric, choose] = useState("p95");
  const matched = trial?.status === "pass";
  const result = matched ? trial : history;
  if (!result)
    return (
      <section>
        <h2>Recruiter job counts</h2>
        <p>{issues[trial?.status] || "Timing data unavailable."}</p>
      </section>
    );
  const baseline = result.baseline[metric],
    candidate = result.candidate?.[metric];
  const maximum = matched
    ? Math.max(baseline, candidate)
    : Math.max(...Object.values(result.baseline));
  const bars = matched
    ? [
        ["Original", baseline],
        ["Pre-aggregated", candidate],
      ]
    : Object.entries(result.baseline);
  const delta = baseline - candidate;
  return (
    <section className="recruiterTrial" aria-label="Recruiter query comparison">
      <div className="tools">
        <h2>
          Recruiter <em>job counts.</em>
        </h2>
        <select
          aria-label="Recruiter query percentile"
          value={metric}
          onChange={(e) => choose(e.target.value)}
        >
          {["p50", "p95", "p99"].map((k) => (
            <option key={k}>{k}</option>
          ))}
        </select>
      </div>
      {issues[trial?.status] && <p role="status">{issues[trial.status]}</p>}
      <p className="caption">
        {matched ? "Local paired comparison" : "Saved baseline only"} · Q05 ·{" "}
        {result.captured.slice(0, 10)} UTC · Synthetic workload
      </p>
      <div className="trialGrid">
        <div aria-live="polite">
          <strong>{time(baseline)}</strong>
          <p>Original query at {metric}</p>
          {matched ? (
            <p>
              {delta === 0
                ? "Equal measured times."
                : `Pre-aggregation was ${time(Math.abs(delta))} ${delta > 0 ? "faster" : "slower"} at ${metric}.`}
            </p>
          ) : (
            <p>
              No paired result is available. A faster query must preserve every
              assigned job and its count.
            </p>
          )}
        </div>
        <div>
          {bars.map(([name, value]) => (
            <div
              key={name}
              className="trialBar"
              data-highlight={
                matched ? name === "Pre-aggregated" : name === metric
              }
            >
              <div>
                {name}
                <b>{time(value)}</b>
              </div>
              <div aria-hidden="true">
                <i
                  style={{
                    width: (maximum ? (value / maximum) * 100 : 0) + "%",
                  }}
                />
              </div>
            </div>
          ))}
        </div>
      </div>
      {matched && (
        <>
          <p>
            Counts matched across {number(result.jobs)} assigned jobs and{" "}
            {number(result.applications)} applications before the top 50 limit.
          </p>
          <details>
            <summary>Median buffer use per run</summary>
            <div className="matrixScroll">
              <table>
                <thead>
                  <tr>
                    <th>Blocks</th>
                    <th>Original</th>
                    <th>Pre-aggregated</th>
                  </tr>
                </thead>
                <tbody>
                  {Object.entries({
                    hits: "Shared hits",
                    reads: "Shared reads",
                    temp_reads: "Temp reads",
                    temp_writes: "Temp writes",
                  }).map(([k, label]) => (
                    <tr key={k}>
                      <th>{label}</th>
                      <td>{number(result.baseline.buffers[k])}</td>
                      <td>{number(result.candidate.buffers[k])}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <p className="caption">
              Shared reads can be served by the operating system cache.
              Temporary blocks indicate work that spilled to temporary files.
            </p>
          </details>
        </>
      )}
      <p className="caption">
        {matched
          ? "Five alternating pairs in one read-only snapshot after a warm-up for each query."
          : history.runs + " measured runs after one warm-up."}{" "}
        High percentiles are estimates near the slowest sample. Database
        execution time excludes browser, network and authenticated role checks.
      </p>
    </section>
  );
}
