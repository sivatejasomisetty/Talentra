"use client";
import { useState } from "react";
import { outcomes } from "./monthly-outcomes.mjs";
import "./monthly-outcomes.css";

const n = (value) => value.toLocaleString("en-US");
const pct = (value) =>
  value === null
    ? "—"
    : value > 0 && value < 0.005
      ? "<0.01%"
      : value.toFixed(2) + "%";

export default function MonthlyOutcomes({
  rows,
  snapshot,
  span,
  source,
  selected,
  onSelect,
}) {
  const [local, pick] = useState("");
  const series = outcomes(rows, snapshot, span);
  const { points } = series;
  const active = points.find((p) => p.key === (selected ?? local));
  const select = onSelect ?? pick;
  const current = active ?? series;
  const max = Math.max(
    1,
    Math.min(100, Math.ceil(Math.max(...points.map((p) => p.rate ?? 0)) * 1.1)),
  );
  const y = (r) => 100 - (r / max) * 100;
  const x = (i) => (100 * (i + 0.5)) / points.length;
  const path = points
    .map((p, i) =>
      p.rate === null
        ? ""
        : (i && points[i - 1].rate !== null ? "L" : "M") +
          x(i) +
          "," +
          y(p.rate),
    )
    .join(" ");
  return (
    <section className="outcome" aria-label="Joined share by submission month">
      <div>
        <div className="kicker">Joined share {source && " · " + source}</div>
        <div aria-live="polite">
          <strong className="outcomeRate">{pct(current.rate)}</strong>
          <div className="outcomeReadout">
            <b>
              {active
                ? active.label + (active.partial ? " · Partial month" : "")
                : "All months shown"}
            </b>
            <p>
              {current.value
                ? n(current.joined) +
                  " of " +
                  n(current.value) +
                  " applications marked joined."
                : "No submissions in this period."}
            </p>
          </div>
        </div>
        {active && (
          <button
            type="button"
            className="secondary outcomeReset"
            onClick={() => select("")}
          >
            Show all months
          </button>
        )}
        <select
          className="outcomePicker"
          aria-label="Inspect submission month"
          value={active?.key ?? ""}
          onChange={(event) => select(event.target.value)}
        >
          <option value="">All displayed months</option>
          {points.map((point) => (
            <option key={point.key} value={point.key}>
              {point.label}
              {point.partial ? " · Partial" : ""}
            </option>
          ))}
        </select>
      </div>
      <div>
        <div className="outcomeKey">
          <span>Submission month · UTC</span>
          <span>Overall {pct(series.rate)}</span>
        </div>
        <div style={{ overflowX: "auto" }}>
          <div
            className="outcomePlot"
            style={{ minWidth: 42 + points.length * 24 }}
          >
            <div aria-hidden="true" className="outcomeScale">
              <span>{max}%</span>
              <span>0%</span>
            </div>
            <div className="outcomeGraph">
              <svg
                aria-hidden="true"
                viewBox="0 0 100 100"
                preserveAspectRatio="none"
              >
                {series.rate !== null && (
                  <line
                    x1="0"
                    x2="100"
                    y1={y(series.rate)}
                    y2={y(series.rate)}
                    stroke="#ae4119"
                    strokeDasharray="5 4"
                    strokeWidth="1.5"
                    vectorEffect="non-scaling-stroke"
                  />
                )}
                <path
                  d={path}
                  fill="none"
                  stroke="#5146cf"
                  strokeWidth="2.5"
                  vectorEffect="non-scaling-stroke"
                />
              </svg>
              {points.map((p, i) => (
                <button
                  type="button"
                  key={p.key}
                  className={p.partial ? "partial" : ""}
                  aria-pressed={p === active}
                  aria-label={
                    p.label +
                    (p.partial ? ", partial month" : "") +
                    (p.value
                      ? ", " +
                        n(p.joined) +
                        " of " +
                        n(p.value) +
                        " joined, " +
                        pct(p.rate)
                      : ", no submissions")
                  }
                  onClick={() => select(p === active ? "" : p.key)}
                >
                  {p.rate === null ? (
                    <span className="noPoint">—</span>
                  ) : (
                    <i style={{ top: y(p.rate) + "%" }} />
                  )}
                  <span className="outcomeTick" data-even={i % 2 === 0}>
                    {p.label.slice(0, 3)}
                    {(i === 0 ||
                      p.key.endsWith("-01") ||
                      i === points.length - 1) && (
                      <small>{" " + p.key.slice(0, 4)}</small>
                    )}
                  </span>
                </button>
              ))}
            </div>
          </div>
        </div>
        <p className="caption">
          Select a month to inspect its submissions. Shading marks partial
          months. The dashed line uses all submissions shown. Recent
          applications have had less time to progress.
        </p>
      </div>
    </section>
  );
}
