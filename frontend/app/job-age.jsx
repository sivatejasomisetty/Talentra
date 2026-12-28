"use client";
import { useState } from "react";
import { ageSummary, edges, exclusions } from "./job-age.mjs";
import { percent } from "./progression.mjs";
import "./job-age.css";

const fmt = (n) => n.toLocaleString("en-US");
const labels = [
  "Up to 7 days",
  "Over 7 to 30",
  "Over 30 to 60",
  "Over 60 to 90",
  "Over 90 days",
];

export default function JobAge({ bands, published, age, asOf }) {
  const [limit, choose] = useState(30);
  const { total, older, quiet } = ageSummary(bands, limit);
  const max = Math.max(1, ...bands.map((row) => row.jobs));
  const simulated = age === undefined;
  return (
    <section className="jobAge" aria-label="Open job age">
      <div className="ageTitle">
        <div>
          <div className="kicker">
            {simulated ? "Synthetic example" : "Workspace"} · {asOf} UTC
          </div>
          <h3>
            How long have jobs been <em>open?</em>
          </h3>
        </div>
        {total > 0 && (
          <label>
            Older than
            <select
              value={limit}
              aria-label="Open longer than"
              onChange={(e) => choose(Number(e.target.value))}
            >
              {edges.slice(1).map((d) => (
                <option key={d} value={d}>
                  {d} days
                </option>
              ))}
            </select>
          </label>
        )}
      </div>
      {total ? (
        <div className="ageChart">
          <div className="ageSummary" aria-live="polite">
            <strong>{percent(older, total)}</strong>
            <p>
              {fmt(older)} of {fmt(total)} open jobs are older than {limit}{" "}
              days.
            </p>
            {older > 0 && (
              <p>
                <b>
                  {fmt(quiet)} of {fmt(older)}
                </b>{" "}
                have no applications since publication.
              </p>
            )}
          </div>
          <div className="ageBars">
            <div className="ageLine ageKey">
              <span>Age in days</span>
              <span>Open</span>
              <span>No applications</span>
            </div>
            {bands.map(({ start_day, jobs, without_applications }, i) => (
              <div
                key={start_day}
                className="ageLine"
                data-older={start_day >= limit}
              >
                <span>{labels[i]}</span>
                <span className="ageRail" aria-hidden="true">
                  <i style={{ width: (jobs * 100) / max + "%" }} />
                </span>
                <b>{fmt(jobs)}</b>
                <span>{fmt(without_applications)}</span>
              </div>
            ))}
          </div>
        </div>
      ) : (
        <p>No open jobs at this cutoff. The rate is unavailable.</p>
      )}
      {simulated ? (
        <p className="ageNote">
          The trend and CSV always use 30 days. This selector only changes the
          breakdown for the last day of the selected period.
        </p>
      ) : (
        <>
          {age.over_capacity > 0 && (
            <p className="ageFlag" role="status">
              Review capacity on {fmt(age.over_capacity)}{" "}
              {age.over_capacity === 1 ? "posting" : "postings"} with more joins
              than positions.
            </p>
          )}
          <details>
            <summary>
              How {fmt(published)} published jobs become {fmt(total)} open jobs
            </summary>
            <p>
              We check visible published jobs in this order. Each excluded job
              counts once.
            </p>
            <dl>
              {Object.entries(exclusions).map(([k, title]) => (
                <div key={k}>
                  <dt>{title}</dt>
                  <dd>{fmt(age[k])}</dd>
                </div>
              ))}
            </dl>
            <p>
              Capacity uses applications currently marked joined, including
              joins before a repost. A job stays eligible through its deadline.
              Age starts at the recorded publication time. Exactly 30 days
              belongs in the younger group.
            </p>
            <p>
              Any application since publication counts as interest, including
              later withdrawals. Check the posting date and distribution of
              older jobs with no applications before extending a deadline.
            </p>
          </details>
        </>
      )}
    </section>
  );
}
