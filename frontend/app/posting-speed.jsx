"use client";
import { useState } from "react";
import { percent } from "./progression.mjs";
import "./posting-speed.css";

const number = (n) => n.toLocaleString("en-US", { maximumFractionDigits: 1 });
const jobs = (n) => number(n) + (n === 1 ? " posting" : " postings");
function elapsed(hours) {
  if (hours === null) return "Unavailable";
  if (hours > 0 && hours < 0.1) return "<0.1 h";
  if (hours < 24) return number(hours) + " h";
  return number(hours / 24) + (hours === 24 ? " day" : " days");
}

export default function PostingSpeed({ speed, postings, sample = false }) {
  const { posted_jobs: total, jobs_with_applications: applied } = postings;
  const [day, pick] = useState(
    () =>
      speed.milestones.filter((m) => m.day <= 30 && m.eligible).at(-1)?.day ||
      7,
  );
  const point = speed.milestones.find((m) => m.day === day);
  const n = point.eligible;
  return (
    <section className="postingSpeed" aria-label="Hiring speed">
      <div className="speedTitle">
        <div>
          <div className="kicker">
            {sample ? "Sample · All assigned jobs" : "Publication cohort"}
          </div>
          <h3>
            From posting to <em>first join.</em>
          </h3>
        </div>
        {total > 0 && (
          <div role="group" aria-label="Time since publication">
            {speed.milestones.map((m) => (
              <button
                type="button"
                key={m.day}
                aria-pressed={day === m.day}
                onClick={() => pick(m.day)}
              >
                Day {m.day}
              </button>
            ))}
          </div>
        )}
      </div>
      {total === 0 ? (
        <p>No eligible publication dates in this window.</p>
      ) : (
        <>
          <div className="speedChart" aria-live="polite" aria-atomic="true">
            {n > 0 ? (
              <>
                <div className="speedLead">
                  <div className="kicker">First join by day {day}</div>
                  <strong>{percent(point.joined, n)}</strong>
                  <span>
                    {number(point.joined)} of {jobs(n)}
                  </span>
                </div>
                <div className="speedBars">
                  {[
                    ["At least one application", point.applied],
                    ["At least one join", point.joined],
                  ].map(([label, value]) => (
                    <div key={label}>
                      <div>
                        {label}
                        <strong>
                          {number(value)} / {number(n)}
                        </strong>
                      </div>
                      <div className="speedTrack" aria-hidden="true">
                        <i style={{ width: (100 * value) / n + "%" }} />
                      </div>
                    </div>
                  ))}
                  <span>
                    {jobs(n - point.applied)} without an application by day{" "}
                    {day}. {number(total - n)} too new to include.
                  </span>
                </div>
              </>
            ) : (
              <p>
                No postings have reached day {day}. A rate is unavailable until
                a full {day} days have passed.
              </p>
            )}
          </div>
          <div className="speedMedians">
            <div>
              <span>Median to first application</span>
              <strong>{elapsed(speed.median_application_hours)}</strong>
              <span>Based on {jobs(applied)}</span>
            </div>
            <div>
              <span>Median to first join</span>
              <strong>{elapsed(speed.median_join_hours)}</strong>
              <span>Based on {jobs(speed.joined_jobs)}</span>
            </div>
          </div>
          <details>
            <summary>Which postings count?</summary>
            <p>
              Each deadline includes only postings old enough to have had the
              full interval. A job counts once, even if several people joined.
              The first join leaves any other openings unconfirmed.
            </p>
            <p>
              Medians use all {jobs(total)} in this report with the
              corresponding event, regardless of the selected day. Both clocks
              start at publication. Only applications submitted since
              publication count.
            </p>
          </details>
        </>
      )}
    </section>
  );
}
