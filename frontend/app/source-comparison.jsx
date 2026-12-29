"use client";
import { useState } from "react";
import { compareSources } from "./source-metrics.mjs";
import "./source-comparison.css";

const number = (n) => n.toLocaleString("en-US");
const percent = (n) =>
  n === null
    ? "—"
    : n > 0 && n < 0.00005
      ? "<0.01%"
      : (100 * n).toFixed(2) + "%";
const measures = {
  rate: [
    "Joined rate",
    "Applications currently marked joined divided by submissions from the same source.",
  ],
  volume: [
    "Application share",
    "Submissions from each source divided by submissions across all sources.",
  ],
  share: [
    "Share of joins",
    "Applications marked joined from each source divided by all applications marked joined.",
  ],
};
export default function SourceComparison({
  rows,
  selected,
  onSelect,
  simulation = false,
}) {
  const [measure, choose] = useState("rate");
  const { series, reference, total, joined } = compareSources(rows, measure);
  const peak = Math.max(0, ...series.map((r) => r.ratio ?? 0));
  const active = series.find((r) => r.label === selected);
  return (
    <section className="sourceCompare" aria-label="Source outcomes">
      <div className="tools">
        <h2>
          Source <em>outcomes.</em>
        </h2>
        <select
          aria-label="Source measure"
          value={measure}
          onChange={(e) => choose(e.target.value)}
        >
          {Object.entries(measures).map(([key, [name]]) => (
            <option key={key} value={key}>
              {name}
            </option>
          ))}
        </select>
      </div>
      <p className="caption">
        {simulation &&
          "Simulation · Selected dates, all sources and statuses. "}
        {measures[measure][1]} Recent submissions have had less time to
        progress.
      </p>
      {!total ? (
        <p role="status">No submissions in this period.</p>
      ) : (
        <>
          <div className="sourceSummary" aria-live="polite">
            <div className="kicker">
              All sources · {number(joined)} joined from {number(total)}{" "}
              applications
            </div>
            {reference !== null && peak > 0 && (
              <p>
                Vertical line at <b>{percent(reference)}</b> · Overall joined
                rate
              </p>
            )}
            {measure === "share" && !joined && (
              <p>No joins in this period. Shares are unavailable.</p>
            )}
          </div>
          <div className="sourceScale caption" aria-hidden="true">
            <span>0%</span>
            <span>{peak ? percent(peak) : ""}</span>
          </div>
          {series.map((r) => (
            <button
              key={r.label}
              type="button"
              className="sourceLine"
              aria-pressed={active === r}
              onClick={() => onSelect(active === r ? "" : r.label)}
            >
              <span>
                {r.label.replaceAll("_", " ")}
                <small>
                  {number(r.numerator)} of {number(r.denominator)}
                </small>
                {!simulation && <small>{number(r.aged_applied)} aged</small>}
              </span>
              <span className="sourceTrack" aria-hidden="true">
                <i
                  style={{ width: (peak ? (100 * r.ratio) / peak : 0) + "%" }}
                />
                {reference !== null && peak > 0 && (
                  <b style={{ left: (100 * reference) / peak + "%" }} />
                )}
              </span>
              <strong>{percent(r.ratio)}</strong>
            </button>
          ))}
          <p className="caption">
            Select a source to focus the report. Select it again to clear. Bars
            scale to the largest value.
          </p>
        </>
      )}
    </section>
  );
}
