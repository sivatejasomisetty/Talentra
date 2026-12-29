"use client";
import { useLayoutEffect, useMemo, useRef, useState } from "react";
import { flushSync } from "react-dom";
import {
  calendar,
  categoryCsv,
  comparison,
  sameCategories,
} from "./category-series.mjs";
import "./studio.css";

const fmt = (n) => n.toLocaleString("en-US");
const pct = (n, d) => (d ? ((100 * n) / d).toFixed(2) + "%" : "—");
function sum(rows) {
  return rows.reduce(
    (t, r) => ({ value: t.value + r.value, joined: t.joined + r.joined }),
    { value: 0, joined: 0 },
  );
}
export default function Categories({
  rows,
  demo = false,
  report,
  verify,
  onDenied,
  onVerified,
  sampleEnd,
}) {
  const [key, pick] = useState(""),
    [metric, rank] = useState("value"),
    [period, setPeriod] = useState(""),
    [hover, look] = useState(null),
    [checking, setChecking] = useState(false),
    [message, notify] = useState("");
  const pending = useRef(null);
  useLayoutEffect(() => () => pending.current?.abort(), [report]);
  const cutoff = new Date(demo ? sampleEnd : report.snapshot_at)
    .toISOString()
    .slice(0, 7);
  const {
    months,
    labels: names,
    cells,
  } = useMemo(() => calendar(rows, cutoff), [rows, cutoff]);
  const filtered = period ? cells.filter((r) => r.month === period) : cells;
  const bars = names
    .map((label) => ({
      label,
      ...sum(filtered.filter((r) => r.label === label)),
    }))
    .sort((a, b) => b[metric] - a[metric]);
  const all = sum(filtered),
    chosen = bars.find((r) => r.label === key) || all;
  const end = period
    ? Math.min(months.length, Math.max(12, months.indexOf(period) + 1))
    : months.length;
  const trendMonths = months.slice(Math.max(0, end - 12), end);
  const byMonth = new Map();
  for (const r of rows) {
    if (key && r.label !== key) continue;
    const prior = byMonth.get(r.month) || { value: 0, joined: 0 };
    byMonth.set(r.month, {
      value: prior.value + r.value,
      joined: prior.joined + r.joined,
    });
  }
  const atMonth = (month) => ({
    month,
    ...(byMonth.get(month) || { value: 0, joined: 0 }),
  });
  const trend = trendMonths.map(atMonth);
  const peak = Math.max(1, ...trend.map((t) => t[metric]));
  const x = (i) =>
      trend.length === 1 ? 300 : 16 + (568 * i) / (trend.length - 1),
    y = (t) => 174 - (152 * t[metric]) / peak;
  const path = trend
    .map((t, i) => (i ? "L" : "M") + x(i) + " " + y(t))
    .join(" ");
  const active =
    trend.find((t) => t.month === hover) ||
    trend.find((t) => t.month === period) ||
    trend.at(-1);
  const prior = active && months[months.indexOf(active.month) - 1];
  const title = metric === "value" ? "Applications" : "Marked joined";
  function download(fresh) {
    const csv = categoryCsv(
      filtered.filter((r) => !key || r.label === key),
      fresh,
    );
    const a = document.createElement("a");
    a.href = URL.createObjectURL(new Blob([csv], { type: "text/csv" }));
    a.download = (demo ? "simulation" : "workspace") + "-categories.csv";
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }
  async function output(print) {
    if (demo) return print ? window.print() : download();
    if (pending.current) return;
    const request = new AbortController();
    pending.current = request;
    setChecking(true);
    notify("");
    let fresh;
    try {
      fresh = await verify(request.signal);
    } catch {
      if (!request.signal.aborted) onDenied();
      return;
    } finally {
      pending.current = null;
      if (!request.signal.aborted) setChecking(false);
    }
    if (request.signal.aborted) return;
    if (
      !sameCategories(rows, fresh.category_months) ||
      new Date(fresh.snapshot_at).toISOString().slice(0, 7) !== cutoff
    ) {
      pick("");
      setPeriod("");
      look(null);
      notify(
        "The data changed. Review the refreshed categories and select your filters again.",
      );
      onVerified(fresh);
      return;
    }
    if (print) {
      // The browser takes its print snapshot synchronously.
      flushSync(() => onVerified(fresh));
      window.print();
    } else {
      download(fresh);
      onVerified(fresh);
    }
  }
  if (!rows.length) return <p>No submissions for the jobs in this report.</p>;
  return (
    <section
      className="catPanel"
      aria-label="Job category analysis"
      aria-busy={checking}
    >
      <div role="status">
        {checking ? "Checking workspace access and totals…" : message}
      </div>
      <div className="catBody" inert={checking}>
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
          <button className="secondary" onClick={() => output(false)}>
            Export CSV ↓
          </button>
          <button className="secondary" onClick={() => output(true)}>
            Print / PDF
          </button>
        </div>
        {demo ? (
          <p>
            Synthetic data · {key || "All categories"} ·{" "}
            {period || "All months"} · 365 days through {sampleEnd.slice(0, 10)}{" "}
            UTC.
          </p>
        ) : (
          <p>
            Estimated from visible job titles · {key || "All categories"} ·{" "}
            {period || "All months"}.{" "}
            {report.report_role === "recruiter"
              ? "Assigned jobs only"
              : "Workspace"}{" "}
            ·{" "}
            {new Date(report.snapshot_at)
              .toISOString()
              .slice(0, 16)
              .replace("T", " ")}{" "}
            UTC. CSV and print recheck access and totals.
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
              <span className="kicker">{active.month}</span>{" "}
              {fmt(active[metric])}
            </strong>
            <p className="catDelta" aria-live="polite">
              {demo && (active.month === months[0] || prior === months[0])
                ? "Partial first month · comparison unavailable"
                : comparison(active, prior && atMonth(prior), metric, cutoff)}
            </p>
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
                d={
                  path + " L" + x(trend.length - 1) + " 174 L" + x(0) + " 174 Z"
                }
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
                  onMouseEnter={() => look(t.month)}
                  onMouseLeave={() => look(null)}
                  onClick={() => setPeriod(period === t.month ? "" : t.month)}
                />
              ))}
            </svg>
            <div className="catDates">
              {trend.map((t) => (
                <button
                  key={t.month}
                  aria-label={
                    new Date(t.month + "-01T00:00:00Z").toLocaleDateString(
                      "en-US",
                      { month: "short", year: "numeric", timeZone: "UTC" },
                    ) + " · " + title + " · " + fmt(t[metric])
                  }
                  title={t.month + " · " + fmt(t[metric])}
                  aria-pressed={period === t.month}
                  onFocus={() => look(t.month)}
                  onBlur={() => look(null)}
                  onMouseEnter={() => look(t.month)}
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
              {trendMonths[0]} — {trendMonths.at(-1)} · Select a month to filter
              the ranking.
              {months.length > 12 && " Use Submission month for earlier dates."}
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
      </div>
    </section>
  );
}
