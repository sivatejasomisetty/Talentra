"use client";
import { useState, useMemo, useEffect } from "react";
import JobAge from "../job-age.jsx";
import ReportHeader from "../report-header";
import snapshot from "../benchmark/results.json";
import catalog from "./catalog.json";
import {
  build,
  format,
  units,
  method,
  shift,
  span,
  summarize,
} from "./series.mjs";
import "./insights.css";

const history = build(snapshot.at);
const end = history.at(-1).date,
  start = history[0].date;
const groups = ["All", ...new Set(catalog.map((r) => r.group))];
const roles = [...new Set(catalog.flatMap((r) => r.roles))].sort();
const fmt = (n) => n.toLocaleString("en-US", { maximumFractionDigits: 2 });
const date = (d) =>
  new Date(d).toLocaleDateString("en-GB", {
    day: "numeric",
    month: "short",
    timeZone: "UTC",
  });
function change(r) {
  if (r.delta === null) return "No comparison";
  const v = units[r.id]
    ? format(r.id, Math.abs(r.delta)).replace(" / 5", "")
    : Math.abs(r.delta).toFixed(2) + " pp";
  return (r.delta > 0 ? "+" : r.delta < 0 ? "−" : "") + v;
}
function Plot({ row, small = false }) {
  const [hover, set] = useState(null);
  const { id, trend, size } = row;
  const valid = trend.filter((t) => t.value != null);
  const high = Math.max(0, ...valid.map((t) => t.value));
  const compare = !small && trend.some((t) => t.prior != null);
  const top =
    Math.max(1, high, ...(compare ? trend.map((t) => t.prior ?? 0) : [])) * 1.1;
  const width = small ? 128 : 620,
    height = small ? 36 : 202;
  const x = (i) =>
    trend.length === 1
      ? width / 2
      : 8 + ((width - 16) * i) / (trend.length - 1);
  const y = (v) => height - 6 - ((height - 12) * v) / top;
  const xy = trend.map((t, i) => (t.value == null ? null : [x(i), y(t.value)]));
  const path = xy
    .map((p, i) => (!p ? "" : (xy[i - 1] ? "L" : "M") + p.join(" ")))
    .join(" ");
  const chosen = hover != null ? trend[hover] : null;
  const accent = "#5146cf";
  const chart = (
    <svg
      className={small ? "spark" : "curve"}
      viewBox={"0 0 " + width + " " + height}
      aria-hidden="true"
    >
      {!small &&
        [0, 0.25, 0.5, 0.75, 1].map((f) => (
          <path
            key={f}
            d={"M8 " + y(top * f) + " H612"}
            stroke="#d9d5ca"
            strokeDasharray={f ? "4 5" : "0"}
          />
        ))}
      {!small &&
        xy.map((p, i) =>
          !p || !xy[i - 1] ? null : (
            <path
              key={i}
              d={
                "M" +
                xy[i - 1].join(" ") +
                " L" +
                p.join(" ") +
                " V196 H" +
                xy[i - 1][0] +
                " Z"
              }
              fill="#5146cf18"
            />
          ),
        )}
      {compare &&
        trend.map((t, i) =>
          t.prior == null ? null : (
            <g key={t.start}>
              {trend[i - 1]?.prior != null && (
                <line
                  x1={x(i - 1)}
                  y1={y(trend[i - 1].prior)}
                  x2={x(i)}
                  y2={y(t.prior)}
                  stroke="#bf572c"
                  strokeWidth="2"
                  strokeDasharray="5 4"
                />
              )}
              <circle
                cx={x(i)}
                cy={y(t.prior)}
                fill="#bf572c"
                r={hover === i ? 5 : 2.6}
              />
            </g>
          ),
        )}
      <path
        d={path}
        fill="none"
        stroke={accent}
        strokeWidth={small ? 2 : 3}
        strokeLinejoin="round"
      />
      {xy.map((p, i) =>
        !p || (small && xy[i + 1] && xy[i - 1]) ? null : (
          <circle
            key={i}
            cx={p[0]}
            cy={p[1]}
            r={small ? 2 : hover === i ? 7 : 3.6}
            fill={hover === i ? "#ed5929" : accent}
          />
        ),
      )}
    </svg>
  );
  if (small) return chart;
  return (
    <div className="trendZone">
      {compare && (
        <div
          className="trendMeta"
          style={{ justifyContent: "start", gap: 18, marginBottom: 10 }}
        >
          <b style={{ color: accent }}>━ Selected period</b>
          <b style={{ color: "#a14521" }}>┄ Prior period</b>
        </div>
      )}
      <div className="trendMeta">
        <span>{size === 1 ? "Daily" : size + "-day intervals"} · UTC</span>
        <strong aria-live="polite">
          {chosen
            ? date(chosen.start) +
              (chosen.start === chosen.end ? "" : " – " + date(chosen.end)) +
              " · " +
              format(id, chosen.value) +
              (compare ? " vs " + format(id, chosen.prior) : "")
            : valid.length
              ? "Peak · " + format(id, high)
              : "No eligible observations"}
        </strong>
      </div>
      <div style={{ overflowX: "auto" }}>
        <div style={{ minWidth: trend.length * 24 }}>
          <div className="trendCanvas">
            {chart}
            <div className="probes" onMouseLeave={() => set(null)}>
              {trend.map((t, i) => (
                <button
                  key={t.start}
                  aria-label={
                    t.start +
                    " to " +
                    t.end +
                    " · " +
                    format(id, t.value) +
                    (compare ? " vs " + format(id, t.prior) : "")
                  }
                  onMouseEnter={() => set(i)}
                  onFocus={() => set(i)}
                  onBlur={() => set(null)}
                  onClick={() => set(i)}
                />
              ))}
            </div>
          </div>
          <div className="trendMeta">
            <span>{date(trend[0].start)}</span>
            <span>
              {size > 1 && span(trend.at(-1).start, trend.at(-1).end) < size
                ? "Final interval is partial"
                : "Inspect a point"}
            </span>
            <span>{date(trend.at(-1).end)}</span>
          </div>
        </div>
      </div>
    </div>
  );
}
function Evidence({ r, snapshotDay, definition }) {
  const { id, now, before } = r;
  const [a, b] = r.inputs.split(" / ");
  const unit = [37, 38, 39, 44].includes(id) ? "₹" : "";
  return (
    <section className="analysisDetail">
      <div className="insightHero">
        <div>
          <div className="kicker">
            {r.group} · KPI {id}
          </div>
          <h2>{r.name}</h2>
          <strong className="score">{format(id, now.value)}</strong>
          <p>
            {before.value == null ? (
              "Prior period unavailable"
            ) : (
              <>
                Prior period <b>{format(id, before.value)}</b>　{change(r)}
              </>
            )}
          </p>
          <div className="basis">
            <span>
              {a}
              <b>
                {unit}
                {fmt(now.a)}
              </b>
            </span>
            {b && (
              <span>
                {b}
                <b>
                  {id === 37 || id === 44 ? "₹" : ""}
                  {fmt(now.b)}
                </b>
              </span>
            )}
          </div>
        </div>
        <Plot key={id} row={r} />
      </div>
      {id === 11 && (
        <JobAge bands={snapshotDay.jobAges} asOf={snapshotDay.date} />
      )}
      <div className="interpret">
        <div>
          <div className="kicker">How to read it</div>
          <p>
            {r.formula} · {method(id)}.
          </p>
        </div>
        <div>
          <div className="kicker">What to check next</div>
          <p>{r.action}</p>
        </div>
      </div>
      {r.channels.length > 0 && (
        <div className="bySource">
          <div className="kicker">By application source · {r.inputs}</div>
          {r.channels.map((c) => (
            <div className="channelRow" key={c.source}>
              <span>{c.source}</span>
              <span className="channelScale">
                <i style={{ width: (c.value ?? 0) + "%" }} />
              </span>
              <span>
                {fmt(c.a)} / {fmt(c.b)}
              </span>
              <b>{format(id, c.value)}</b>
            </div>
          ))}
          <p className="caption">
            Recent applicants have had less time to progress. Compare cohorts of
            similar age before changing your sourcing mix.
          </p>
        </div>
      )}
      <details>
        <summary>Calculation notes & data readiness</summary>
        {(definition.name !== r.name || definition.formula !== r.formula) && (
          <dl className="metricDefinitions">
            <div>
              <dt>Planning register</dt>
              <dd>
                {definition.name} · {definition.formula}
              </dd>
            </div>
            <div>
              <dt>Shown in this example</dt>
              <dd>
                {r.name} · {r.formula}
              </dd>
            </div>
          </dl>
        )}
        <p>{r.rule}</p>
        <p>
          Proposed source · <code>{r.source}</code>
        </p>
        <p>
          {
            {
              Model:
                "Related tables exist. Calculation awaits live verification.",
              Partial: "An existing measure uses a different definition.",
              Gap: "Additional attribution or event evidence is required.",
            }[r.state]
          }{" "}
          All displayed results are simulated. Missing denominators appear as a
          dash. Changes in rates use percentage points (pp).
        </p>
      </details>
    </section>
  );
}
export default function InsightsSimulation({ definitions }) {
  const [from, setFrom] = useState(shift(end, -89)),
    [to, setTo] = useState(end),
    [preset, setPreset] = useState("90");
  const [group, choose] = useState("All"),
    [role, scope] = useState(""),
    [query, find] = useState(""),
    [sort, order] = useState("guide"),
    [metric, select] = useState(4);
  useEffect(() => {
    const id = Number(new URLSearchParams(location.search).get("metric"));
    if (catalog.some((row) => row.id === id)) select(id);
  }, []);
  const valid = from >= start && to <= end && from <= to && !!to;
  const prior = valid ? shift(from, -span(from, to)) : null;
  const records = useMemo(() => {
    if (!valid) return [];
    const rows = history.filter((d) => d.date >= from && d.date <= to);
    const before = history.filter((d) => d.date >= prior && d.date < from);
    return catalog.map((r) => ({ ...r, ...summarize(r.id, rows, before) }));
  }, [from, to, prior, valid]);
  const filtered = records.filter(
    (r) =>
      (group === "All" || r.group === group) &&
      (!role || r.roles.includes(role)) &&
      [r.name, r.section, r.inputs, r.formula]
        .join(" ")
        .toLowerCase()
        .includes(query.toLowerCase().trim()),
  );
  if (sort === "name") filtered.sort((a, b) => a.name.localeCompare(b.name));
  if (sort === "priority")
    filtered.sort((a, b) => a.priority.localeCompare(b.priority));
  if (sort === "section")
    filtered.sort((a, b) => a.section.localeCompare(b.section));
  const active = filtered.find((r) => r.id === metric) || filtered[0];
  function range(n) {
    setPreset(n);
    if (n !== "custom") {
      setTo(end);
      setFrom(shift(end, 1 - Number(n)));
    }
  }
  function reset() {
    range("90");
    choose("All");
    find("");
    scope("");
    order("guide");
    select(4);
  }
  function download() {
    const data = [
      [
        "Simulation",
        "Metric",
        "From UTC",
        "Through UTC",
        "Method",
        "Inputs",
        "A",
        "B",
        "Result",
        "Previous",
        "Change",
      ],
      ...filtered.map((r) => [
        "Synthetic",
        r.name,
        from,
        to,
        method(r.id),
        r.inputs,
        r.now.a,
        r.inputs.includes(" / ") ? r.now.b : "",
        format(r.id, r.now.value),
        format(r.id, r.before.value),
        change(r),
      ]),
    ];
    const a = document.createElement("a");
    a.href = URL.createObjectURL(
      new Blob(
        [
          "\ufeff" +
            data
              .map((row) =>
                row
                  .map((v) => '"' + String(v).replaceAll('"', '""') + '"')
                  .join(","),
              )
              .join("\r\n"),
        ],
        { type: "text/csv;charset=utf-8" },
      ),
    );
    a.download = "Talentra-simulation-" + to + ".csv";
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }
  return (
    <main className="shell bench insight">
      <ReportHeader view="Analytics" simulate at={snapshot.at} />
      <div className="tools">
        <h1>
          Performance <em>review.</em>
        </h1>
        <select
          aria-label="Reporting range"
          value={preset}
          onChange={(e) => range(e.target.value)}
        >
          {[10, 30, 90, 365].map((n) => (
            <option key={n} value={n}>
              Last {n} days
            </option>
          ))}
          <option value="custom">Custom dates</option>
        </select>
        <button className="secondary" onClick={reset}>
          Reset
        </button>
        <button
          className="secondary"
          disabled={!filtered.length}
          onClick={download}
        >
          Export CSV ↓
        </button>
      </div>
      {preset === "custom" && (
        <div className="tools">
          {[
            ["From", from, setFrom],
            ["Through", to, setTo],
          ].map(([label, v, set]) => (
            <label key={label}>
              {label}{" "}
              <input
                type="date"
                min={start}
                max={end}
                value={v}
                onChange={(e) => set(e.target.value)}
              />
            </label>
          ))}
        </div>
      )}
      <p className="caption">
        {valid
          ? from +
            " — " +
            to +
            (prior >= start
              ? " · Compared with " + prior + " — " + shift(from, -1)
              : " · No complete prior window")
          : "Select an ordered date range within " + start + " — " + end}
        . Synthetic example · role filters change the metric list only.
      </p>
      <div className="impact">
        {groups.map((g) => (
          <button key={g} aria-pressed={group === g} onClick={() => choose(g)}>
            {g}{" "}
            <small>
              {records.filter((r) => g === "All" || r.group === g).length}
            </small>
          </button>
        ))}
      </div>
      <div className="tools filters">
        <input
          aria-label="Find metric"
          placeholder="Find a metric or topic…"
          value={query}
          onChange={(e) => find(e.target.value)}
        />
        <select
          aria-label="Perspective"
          value={role}
          onChange={(e) => scope(e.target.value)}
        >
          <option value="">All roles</option>
          {roles.map((r) => (
            <option key={r}>{r}</option>
          ))}
        </select>
        <select
          aria-label="Sort metrics"
          value={sort}
          onChange={(e) => order(e.target.value)}
        >
          <option value="guide">Guide order</option>
          <option value="section">By topic</option>
          <option value="name">Name A–Z</option>
          <option value="priority">Priority first</option>
        </select>
      </div>
      {active ? (
        <div className="review">
          <div className="lineup">
            <div className="kicker">
              {filtered.length} metrics · Select to explore
            </div>
            <div className="roster">
              {filtered.map((r) => (
                <button
                  key={r.id}
                  aria-pressed={active.id === r.id}
                  onClick={() => select(r.id)}
                >
                  <span>{r.name}</span>
                  <Plot small row={r} />
                  <b>{format(r.id, r.now.value)}</b>
                </button>
              ))}
            </div>
          </div>
          <Evidence
            key={active.id + from + to}
            r={active}
            definition={definitions[active.id]}
            snapshotDay={history.find((row) => row.date === to)}
          />
        </div>
      ) : (
        <p role="status">
          {valid
            ? "No metrics match this combination. Try another group or role."
            : "Choose valid dates to view the report."}
        </p>
      )}
      <p className="caption">
        Hiring milestones follow the simulated submission cohorts. Additional
        inputs are illustrative.{" "}
        <a href="/benchmark">See measured database benchmarks →</a>
      </p>
    </main>
  );
}
