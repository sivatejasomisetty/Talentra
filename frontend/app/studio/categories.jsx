"use client";
import { useState } from "react";
import "./studio.css";

const fmt = (n) => n.toLocaleString("en-US");
const pct = (n, d) => (d ? ((100 * n) / d).toFixed(2) + "%" : "—");
function sum(rows) {
  return rows.reduce(
    (t, r) => ({ value: t.value + r.value, joined: t.joined + r.joined }),
    { value: 0, joined: 0 },
  );
}
export default function Categories({ rows, demo = false }) {
  const [key, pick] = useState(""),
    [metric, rank] = useState("value"),
    [period, setPeriod] = useState(""),
    [hover, look] = useState(null);
  const months = [...new Set(rows.map((r) => r.month))].sort();
  const names = [...new Set(rows.map((r) => r.label))].sort();
  const filtered = rows.filter((r) => !period || r.month === period);
  const bars = names
    .map((label) => ({
      label,
      ...sum(filtered.filter((r) => r.label === label)),
    }))
    .sort((a, b) => b[metric] - a[metric]);
  const all = sum(filtered),
    chosen = bars.find((r) => r.label === key) || all;
  const trend = months.map((month) => ({
    month,
    ...sum(rows.filter((r) => r.month === month && (!key || r.label === key))),
  }));
  const peak = Math.max(1, ...trend.map((t) => t[metric]));
  const x = (i) =>
      trend.length === 1 ? 300 : 16 + (568 * i) / (trend.length - 1),
    y = (t) => 174 - (152 * t[metric]) / peak;
  const path = trend
    .map((t, i) => (i ? "L" : "M") + x(i) + " " + y(t))
    .join(" ");
  const active =
    trend[hover] || trend.find((t) => t.month === period) || trend.at(-1);
  const title = metric === "value" ? "Applications" : "Marked joined";
  function download() {
    const csv = [
      "Month UTC,Category,Applications,Marked joined",
      ...filtered
        .filter((r) => !key || r.label === key)
        .map((r) =>
          [
            r.month,
            '"' +
              r.label.replace(/^[=+@\-\s]/, "'$&").replaceAll('"', '""') +
              '"',
            r.value,
            r.joined,
          ].join(","),
        ),
    ].join("\r\n");
    const a = document.createElement("a");
    a.href = URL.createObjectURL(new Blob([csv], { type: "text/csv" }));
    a.download = (demo ? "simulation" : "workspace") + "-categories.csv";
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }
  if (!rows.length) return <p>No applications in this workspace.</p>;
  return (
    <section className="catPanel">
      <div className="tools catTools">
        {demo ? (
          <h1>
            Job <em>categories.</em>
          </h1>
        ) : (
          <h2>
            Applications by <em>job category</em>
          </h2>
        )}
        <select
          aria-label="Submission month"
          value={period}
          onChange={(e) => setPeriod(e.target.value)}
        >
          <option value="">All months</option>
          {months.map((m) => (
            <option key={m}>{m}</option>
          ))}
        </select>
        <button
          className="secondary"
          onClick={() => {
            pick("");
            setPeriod("");
            rank("value");
          }}
        >
          Reset
        </button>
        <button className="secondary" onClick={download}>
          Export CSV ↓
        </button>
        <button className="secondary" onClick={() => window.print()}>
          Print / PDF
        </button>
      </div>
      {!demo && (
        <p>
          Estimated from job titles · staffing categories are shown separately
          below.
        </p>
      )}
      <div className="catStats benchstats" aria-live="polite">
        {[
          ["Applications", fmt(chosen.value)],
          ["Marked joined", fmt(chosen.joined)],
          ["Joined rate", pct(chosen.joined, chosen.value)],
          ["Share of volume", pct(chosen.value, all.value)],
        ].map(([l, n]) => (
          <div key={l}>
            <div className="kicker">{l}</div>
            <strong>{n}</strong>
          </div>
        ))}
      </div>
      <div className="catGrid">
        <article>
          <div className="catTools tools">
            <h3>Category ranking</h3>
            <select
              aria-label="Rank categories"
              value={metric}
              onChange={(e) => rank(e.target.value)}
            >
              <option value="value">Applications</option>
              <option value="joined">Marked joined</option>
            </select>
          </div>
          <p>{period || "All months"} · Select a bar to inspect its trend</p>
          {bars.map((b) => (
            <button
              className="catBar comparison-row"
              key={b.label}
              aria-pressed={key === b.label}
              onClick={() => pick(key === b.label ? "" : b.label)}
            >
              <span>{b.label}</span>
              <span>
                <i
                  style={{
                    background: key === b.label ? "#ed5929" : "#5146cf",
                    width: (100 * b[metric]) / (bars[0][metric] || 1) + "%",
                  }}
                />
              </span>
              <b>{fmt(b[metric])}</b>
            </button>
          ))}
        </article>
        <article>
          <h3>{key || "All categories"}</h3>
          <p>{title} by submission month · UTC</p>
          <strong className="trendRead">
            <span className="kicker">{active.month}</span> {fmt(active[metric])}
          </strong>
          <svg
            viewBox="0 0 600 195"
            role="img"
            aria-label={title + " monthly trend"}
          >
            {[22, 60, 98, 136, 174].map((h) => (
              <path
                key={h}
                d={"M16 " + h + "H584"}
                stroke="#dedce8"
                strokeDasharray="5 5"
              />
            ))}
            <path
              d={path + " L" + x(trend.length - 1) + " 174 L" + x(0) + " 174 Z"}
              fill="#584ad218"
            />
            <path d={path} stroke="#5548ce" strokeWidth="4" fill="none" />
            {trend.map((t, i) => (
              <circle
                key={t.month}
                cx={x(i)}
                cy={y(t)}
                r={active === t ? 8 : 5}
                fill={active === t ? "#ed5929" : "#5548ce"}
              />
            ))}
            {trend.map((t, i) => (
              <rect
                key={t.month}
                x={x(i) - 284 / Math.max(1, trend.length - 1)}
                width={568 / Math.max(1, trend.length - 1)}
                height="195"
                fill="transparent"
                style={{ cursor: "pointer" }}
                onMouseEnter={() => look(i)}
                onMouseLeave={() => look(null)}
                onClick={() => setPeriod(period === t.month ? "" : t.month)}
              />
            ))}
          </svg>
          <div className="catDates">
            {trend.map((t, i) => (
              <button
                key={t.month}
                aria-label={t.month + " · " + fmt(t[metric])}
                title={t.month + " · " + fmt(t[metric])}
                aria-pressed={period === t.month}
                onFocus={() => look(i)}
                onBlur={() => look(null)}
                onMouseEnter={() => look(i)}
                onMouseLeave={() => look(null)}
                onClick={() => setPeriod(period === t.month ? "" : t.month)}
              >
                {new Date(t.month + "-01T00:00:00Z").toLocaleDateString(
                  "en-US",
                  { month: "short", timeZone: "UTC" },
                )}
              </button>
            ))}
          </div>
          <p>
            {months[0]} — {months.at(-1)} · Select a month to filter the ranking
          </p>
        </article>
      </div>
      <p>
        Joined rate counts applications currently marked joined divided by
        submissions in the selection. Recent months have had less time to
        progress.{" "}
        {demo
          ? "Category assignments are simulated."
          : "Categories are estimated from visible job titles. Unmatched titles are unclassified."}
      </p>
    </section>
  );
}
