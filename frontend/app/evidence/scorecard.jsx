"use client";
import { useState } from "react";
import { indicators, percent } from "./scorecard.mjs";
import register from "./decisions.json";
import "./scorecard.css";

const { people, metrics } = register;
const fmt = (n) => n.toLocaleString("en-US");
const groups = [...new Set(metrics.map((m) => m.group))].sort();
const states = ["Model", "Partial", "Gap"];
const labels = { Model: "Modelled", Partial: "Partial", Gap: "Gap" };

function Decisions() {
  const [role, setRole] = useState("Recruiter");
  const owner = people.find((p) => p.role === role);
  const measure = metrics.find((m) => Number(m.id) === owner.metric);
  return (
    <div className="stakeholder">
      <label>
        Decision owner
        <select value={role} onChange={(e) => setRole(e.target.value)}>
          {people.map((p) => (
            <option key={p.role}>{p.role}</option>
          ))}
        </select>
      </label>
      <div aria-live="polite">
        <h3>{owner.action}</h3>
        <dl>
          <dt>Measure {measure.id}</dt>
          <dd>
            <strong>{measure.name}</strong> · {measure.formula}
          </dd>
          <dt>Counting rule</dt>
          <dd>{measure.rule}</dd>
          <dt>Visibility</dt>
          <dd>{owner.boundary}</dd>
          <dt>Test before use</dt>
          <dd>{owner.test}</dd>
        </dl>
      </div>
      <p className="caption">
        Planning examples only. Choosing a role here grants no permissions.
      </p>
    </div>
  );
}

function Register() {
  const [group, choose] = useState("");
  const [state, filter] = useState("");
  const [q, search] = useState("");
  const matches = metrics.filter(
    (m) =>
      (!group || group === m.group) &&
      (!state || state === m.state) &&
      [m.name, m.section, m.formula, m.rule]
        .join(" ")
        .toLowerCase()
        .includes(q.trim().toLowerCase()),
  );
  return (
    <div className="metricRegister">
      <p className="caption">
        These {metrics.length} definitions come from the team’s presentation
        register. The planning labels describe available data models. Each
        metric still needs its own validation.
      </p>
      <div className="registerInputs">
        <input
          type="search"
          aria-label="Find a metric"
          placeholder="Find a metric"
          value={q}
          onChange={(e) => search(e.target.value)}
        />
        <select
          aria-label="Impact group"
          value={group}
          onChange={(e) => choose(e.target.value)}
        >
          <option value="">All perspectives</option>
          {groups.map((g) => (
            <option key={g}>{g}</option>
          ))}
        </select>
        <select
          aria-label="Planning status"
          value={state}
          onChange={(e) => filter(e.target.value)}
        >
          <option value="">All planning labels</option>
          {states.map((s) => (
            <option key={s} value={s}>
              {labels[s]}
            </option>
          ))}
        </select>
        <button
          className="secondary"
          onClick={() => {
            search("");
            filter("");
            choose("");
          }}
        >
          Clear filters
        </button>
      </div>
      <p role="status">
        {matches.length} of {metrics.length} metrics
      </p>
      {matches.length === 0 && <p>Try another search or clear the filters.</p>}
      <div className="registerList">
        {matches.map((m) => (
          <details key={m.id}>
            <summary>
              {m.name} <small>{labels[m.state]}</small>
            </summary>
            <p className="caption">
              {m.group} · {m.section} · #{m.id}
            </p>
            <strong>{m.formula}</strong>
            <p>{m.rule}</p>
          </details>
        ))}
      </div>
    </div>
  );
}

const checks = [
  {
    title: "Access revoked",
    result: "Access closed",
    before:
      "The assigned recruiter could open one workspace and review its one application.",
    after:
      "After a second session revoked the role, the next request returned no workspaces or jobs. Analytics returned 403 and the old queue link returned 404. The employer still saw one application.",
    next: "Repeat with the production identity provider and two open browser tabs.",
  },
  {
    title: "Wrong workspace",
    result: "Report denied",
    before:
      "A recruiter had permission for one employer. A candidate had a personal account.",
    after:
      "Both the recruiter requesting another tenant and the candidate requesting employer analytics received 403. Missing and expired credentials returned 401.",
    next: "Verify every role with real staging accounts before opening access.",
  },
  {
    title: "Hiring totals",
    result: "8 of 8 agreed",
    before:
      "One job, one applicant, one submission and no joins in the demo workspace.",
    after:
      "For the employer and recruiter, current stages added up to submissions over 10, 30, 90 and 365 days. Changed, waiting and missing history also reconciled in every window.",
    next: "Repeat with larger cohorts, skipped stages and late events. This fixture cannot establish hiring performance.",
  },
  {
    title: "Simultaneous requests",
    result: "7 of 7 waited",
    before:
      "Two independent database sessions competed for the same record in each test.",
    after:
      "The second request waited and recovered after rollback for wallet retries, gig acceptance, withdrawal during acceptance, subscription overlap, device registration, placement revocation and primary phone creation.",
    next: "Measure concurrent load and verify outcomes after commit as well as rollback.",
  },
];

function AccessChecks() {
  const [active, select] = useState(0);
  const check = checks[active];
  return (
    <div>
      <p className="caption">
        28 Dec 2026 · PostgreSQL 18.7 · V031 · Isolated demo with signed test
        identities. These observations are separate from the scale benchmark.
      </p>
      <div className="measureGrid">
        <div>
          {checks.map(({ title }, i) => (
            <button
              type="button"
              key={title}
              aria-pressed={active === i}
              onClick={() => select(i)}
            >
              {title} <span aria-hidden="true">→</span>
            </button>
          ))}
        </div>
        <article aria-live="polite">
          <div className="kicker">{check.title}</div>
          <strong className="checkResult">{check.result}</strong>
          <p>{check.before}</p>
          <p>{check.after}</p>
          <div className="kicker">Before launch</div>
          <p>{check.next}</p>
        </article>
      </div>
    </div>
  );
}

const tabs = ["Measures", "Stakeholders", "KPI register", "Access checks"];
export default function Scorecard({ report }) {
  const [tab, set] = useState(0);
  const [active, pick] = useState(0);
  const rows = indicators(report.audit, report.market);
  const metric = rows[active];
  return (
    <section
      className="scorecard"
      id="scorecard"
      aria-label="Decision scorecard"
    >
      <div className="scoreHead">
        <h2>
          Decision <em>scorecard.</em>
        </h2>
        <div role="group" aria-label="Scorecard view">
          {tabs.map((title, i) => (
            <button
              key={title}
              className="secondary"
              aria-pressed={i === tab}
              onClick={() => set(i)}
            >
              {title}
            </button>
          ))}
        </div>
      </div>
      {tab === 0 ? (
        <div className="measureGrid">
          <div>
            {rows.map(({ title, numerator, denominator }, i) => (
              <button
                type="button"
                key={title}
                onClick={() => pick(i)}
                aria-pressed={i === active}
              >
                {title}
                <b>{percent(numerator, denominator)}</b>
              </button>
            ))}
          </div>
          <article aria-live="polite">
            <div className="kicker">{metric.title} · Synthetic</div>
            <strong>{percent(metric.numerator, metric.denominator)}</strong>
            <p>
              {fmt(metric.numerator)} of {fmt(metric.denominator)} {metric.unit}{" "}
              · {report.captured.slice(0, 10)} UTC
            </p>
            <p>
              {metric.denominator
                ? metric.meaning
                : "No eligible records at this cutoff."}
            </p>
            <div className="kicker">Next check</div>
            <p>{metric.action}</p>
          </article>
        </div>
      ) : tab === 1 ? (
        <Decisions />
      ) : tab === 2 ? (
        <Register />
      ) : (
        <AccessChecks />
      )}
    </section>
  );
}
