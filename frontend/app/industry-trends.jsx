"use client";
import { useEffect, useState } from "react";
import { Share } from "./visuals";
import series from "./industry-trends.json";
import "./industry-trends.css";

const names = Object.keys(series);
const colors = ["#5044ca", "#ae451b"];
const fmt = (n) => n.toLocaleString("en-US");
const pct = (n) => (n > 0 ? "+" : "") + n.toFixed(1) + "%";
const relative = (points) =>
  points.map((n) => (100 * (n - points[0])) / points[0]);

export default function IndustryTrends({ source, months }) {
  const [pair, setPair] = useState(["Software", "Hardware"]);
  const [month, pick] = useState(12);
  useEffect(() => {
    const query = new URLSearchParams(location.search);
    const proposed = query.getAll("compare");
    if (
      proposed.length !== 2 ||
      new Set(proposed).size !== 2 ||
      !proposed.every((k) => names.includes(k))
    )
      return;
    setPair(proposed);
    const date = months.indexOf(query.get("asOf"));
    if (date >= 0) pick(date);
  }, [months]);
  const rows = pair.map((name) => ({
    name,
    ...series[name],
    trend: relative(series[name].values),
  }));
  const values = rows.flatMap((r) => r.trend);
  const step = Math.max(
    5,
    5 * Math.ceil((Math.max(...values) - Math.min(...values)) / 25),
  );
  const high = step * Math.ceil(Math.max(...values) / step);
  const low = step * Math.floor(Math.min(...values) / step);
  const ticks = Array.from(
    { length: 1 + (high - low) / step },
    (_, i) => high - i * step,
  );
  const y = (value) => (100 * (high - value)) / (high - low || 1);
  const x = (i) => (100 * i) / (months.length - 1);
  const query = new URLSearchParams(pair.map((name) => ["compare", name]));
  query.set("asOf", months[month]);
  return (
    <section
      id="trends"
      className="industryTrends"
      aria-label="Compare industry trends"
    >
      <div>
        <div className="kicker">India / {names.length} industries</div>
        <h2>
          Two industries, <em>one baseline.</em>
        </h2>
        <p>
          Compare changes in hiring activity since November 2025. Each line
          starts at its own November index level.
        </p>
        {rows.map(({ name, values, trend, page }, i) => (
          <div
            className="trendChoice"
            key={i}
            style={{ "--series": colors[i] }}
          >
            <label className="trendSelector">
              <span aria-hidden="true">{name}</span>
              <select
                value={name}
                aria-label={i ? "Second industry" : "First industry"}
                onChange={(e) =>
                  setPair(
                    pair.map((key, k) => (k === i ? e.target.value : key)),
                  )
                }
              >
                {names.map((k) => (
                  <option key={k} disabled={pair[1 - i] === k}>
                    {k}
                  </option>
                ))}
              </select>
            </label>
            <div>
              <span>
                {fmt(values[0])} → {fmt(values[month])} points
              </span>
              <strong>{pct(trend[month])}</strong>
            </div>
            <a href={source + "#page=" + page} target="_blank" rel="noreferrer">
              JobSpeak · page {page} ↗
            </a>
          </div>
        ))}
      </div>
      <div>
        <div className="trendHeader">
          <strong>{months[month]}</strong>
          <Share path={"/?" + query + "#trends"} />
        </div>
        <div
          className="trendPlot"
          aria-hidden="true"
          onClick={(e) => {
            const rect = e.currentTarget.getBoundingClientRect();
            pick(
              Math.max(
                0,
                Math.min(
                  12,
                  Math.round(((e.clientX - rect.left) * 12) / rect.width),
                ),
              ),
            );
          }}
        >
          {ticks.map((tick) => (
            <span
              key={tick}
              className={tick === 0 ? "zero" : ""}
              style={{ top: y(tick) + "%" }}
            >
              <b>{tick}%</b>
            </span>
          ))}
          <svg viewBox="0 0 100 100" preserveAspectRatio="none">
            <line
              x1={x(month)}
              x2={x(month)}
              y1="0"
              y2="100"
              stroke="#746f66"
              vectorEffect="non-scaling-stroke"
            />
            {rows.map(({ trend, name }, i) => (
              <polyline
                key={name}
                points={trend.map((v, j) => x(j) + "," + y(v)).join(" ")}
                fill="none"
                stroke={colors[i]}
                strokeWidth="3"
                vectorEffect="non-scaling-stroke"
                strokeDasharray={i ? "7 4" : undefined}
                strokeLinejoin="round"
              />
            ))}
          </svg>
          {rows.map(({ name, trend }, i) => (
            <i
              key={name}
              style={{
                left: x(month) + "%",
                top: y(trend[month]) + "%",
                background: colors[i],
              }}
            />
          ))}
        </div>
        <div className="trendAxis">
          <span>Nov ’25</span>
          <span>May ’26</span>
          <span>Nov ’26</span>
        </div>
        <input
          type="range"
          min="0"
          max={months.length - 1}
          value={month}
          aria-label="Compare through month"
          aria-valuetext={
            months[month] +
            ". " +
            rows.map((r) => r.name + " " + pct(r.trend[month])).join(", ")
          }
          onChange={(e) => pick(+e.target.value)}
        />
        <p className="trendFoot">
          Move the slider to inspect a month. The index measures postings and
          recruiter searches. It doesn’t count jobs, applications or hires.
        </p>
      </div>
    </section>
  );
}
