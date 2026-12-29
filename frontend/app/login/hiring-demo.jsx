"use client";
import { useState } from "react";
import { QueueBreakdown } from "../queue.jsx";
import { actions } from "../queue.mjs";
import {
  sampleQueue,
  sampleSpeed,
  personalId,
  remaining,
} from "./hiring-demo.mjs";
import PostingSpeed from "../posting-speed";
import "../hiring.css";
import "./hiring-demo.css";

export default function HiringDemo({ candidate, jobs, dispatch, switchTo }) {
  const [index, pick] = useState(0),
    [focus, filter] = useState("all"),
    [offset, page] = useState(0);
  const [message, say] = useState("");
  const [speed, viewSpeed] = useState(false);
  const job = jobs[index];
  const personal = jobs[0].applications.find((r) => r.id === personalId);
  function select(next) {
    filter(next);
    page(0);
    say("");
  }
  function update(row, stage) {
    if (
      !window.confirm(
        stage === "withdrawn"
          ? "Withdraw your sample application?"
          : "Move " + row.id + " to " + stage + "?",
      )
    )
      return;
    dispatch({
      type: candidate ? "withdraw" : "review",
      job: job.id,
      id: row.id,
      version: row.row_version,
      stage,
    });
    page(0);
    say(row.id + " moved to " + stage + ".");
  }
  const report = candidate ? null : sampleQueue(job, focus, offset);
  const places = remaining(job);
  return (
    <section className="workbench sampleQueue" aria-label="Sample hiring">
      <div className="tools">
        <button
          className="secondary"
          onClick={() => switchTo(candidate ? "recruiter" : "candidate")}
        >
          Switch to {candidate ? "Recruiter" : "Candidate"} sample →
        </button>
        <button
          className="secondary"
          onClick={() => {
            dispatch({ type: "reset" });
            viewSpeed(false);
            pick(0);
            select("all");
          }}
        >
          Reset applications
        </button>
      </div>
      <p role="status">{message}</p>
      {candidate ? (
        <article aria-label="My Frontend engineer application">
          <div>
            <div className="kicker">{personal.id} · My application</div>
            <h3>{jobs[0].title}</h3>
            <b>{personal.stage}</b>
          </div>
          {actions[personal.stage] && (
            <button
              className="secondary"
              onClick={() => update(personal, "withdrawn")}
            >
              Withdraw application
            </button>
          )}
        </article>
      ) : (
        <>
          <div className="tools">
            {jobs.map((j, i) => (
              <button
                className="secondary"
                key={j.id}
                aria-pressed={!speed && index === i}
                onClick={() => {
                  viewSpeed(false);
                  pick(i);
                  select("all");
                }}
              >
                {j.title}
              </button>
            ))}
            <button
              className="secondary"
              aria-pressed={speed}
              onClick={() => viewSpeed(true)}
            >
              Hiring speed
            </button>
          </div>
          {speed ? (
            <PostingSpeed sample {...sampleSpeed(jobs)} />
          ) : (
            <>
              <p>
                {places} of {job.positions} positions open.{" "}
                {index === 0 &&
                  "Application FE-001 belongs to the Candidate sample. Switch roles to see your decision."}
              </p>
              <QueueBreakdown report={report} focus={focus} choose={select} />
              {!report.items.length && (
                <p>No applications match this filter.</p>
              )}
              {report.items.map((row) => (
                <article key={row.id} aria-label={row.id}>
                  <span>{row.id}</span>
                  <span>Submitted {row.submitted_at.slice(0, 10)} UTC</span>
                  <b>{row.stage}</b>
                  {actions[row.stage] && (
                    <form
                      key={row.row_version}
                      onSubmit={(e) => {
                        e.preventDefault();
                        update(row, e.currentTarget.elements.stage.value);
                      }}
                    >
                      <select
                        name="stage"
                        aria-label={"Next stage for " + row.id}
                        defaultValue=""
                        required
                      >
                        <option disabled value="">
                          Next stage
                        </option>
                        {actions[row.stage].map((s) => (
                          <option
                            key={s}
                            value={s}
                            disabled={!places && s === "joined"}
                          >
                            {s}
                          </option>
                        ))}
                      </select>
                      <button className="secondary">Update</button>
                    </form>
                  )}
                </article>
              ))}
              {(offset > 0 || report.selected > 25) && (
                <div className="tools">
                  <button
                    className="secondary"
                    disabled={!offset}
                    onClick={() => page(offset - 25)}
                  >
                    Previous
                  </button>
                  Page {1 + offset / 25} of {Math.ceil(report.selected / 25)}
                  <button
                    className="secondary"
                    disabled={offset + 25 >= report.selected}
                    onClick={() => page(offset + 25)}
                  >
                    Next
                  </button>
                </div>
              )}
              <div className="tools">
                <button className="secondary" onClick={() => switchTo("employer_admin")}>
                  See employer capacity →
                </button>
                <a href="/studio?view=simulation">Explore simulated applications →</a>
              </div>
            </>
          )}
        </>
      )}
      <p>This sample resets on sign-out or reload.</p>
    </section>
  );
}
