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

const tabs = ["Measures", "Stakeholders", "KPI register"];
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
      ) : (
        <Register />
      )}
    </section>
  );
}
