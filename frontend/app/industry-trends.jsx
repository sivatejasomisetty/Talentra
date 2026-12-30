"use client";
import { useEffect, useState } from "react";
import { Share } from "./visuals";
import series from "./industry-trends.json";
import "./industry-trends.css";

const names = Object.keys(series);
const colors = ["#5044ca", "#ae451b"];
const fmt = (n) => n.toLocaleString("en-US");
const pct = (n) =>
  (n > 0 ? "+" : "") + n.toFixed(n !== 0 && Math.abs(n) < 0.05 ? 2 : 1) + "%";
const relative = (points, start) =>
  points.map((n) => (100 * (n - points[start])) / points[start]);

function exportPeriod(rows, months, start, month, source) {
  const lines = [
    [
      "Industry",
      "Baseline month",
      "Baseline index",
      "Month",
      "Index points",
      "Change (%)",
      "Naukri JobSpeak source",
    ],
  ];
  for (const { name, values, trend, page } of rows) {
    for (let i = start; i <= month; i++) {
      lines.push([
        name,
        months[start],
        values[start],
        months[i],
        values[i],
        trend[i].toFixed(4),
        source + "#page=" + page,
      ]);
    }
  }
  const csv = lines
    .map((row) =>
      row
        .map((value) => '"' + String(value).replaceAll('"', '""') + '"')
        .join(","),
    )
    .join("\r\n");
  const link = document.createElement("a");
  link.href = URL.createObjectURL(
    new Blob([csv], { type: "text/csv;charset=utf-8" }),
  );
  link.download = (
    "talentra-jobspeak-" +
    months[start] +
    "-to-" +
    months[month] +
    ".csv"
  ).replaceAll(" ", "-");
  try {
    link.click();
  } finally {
    setTimeout(() => URL.revokeObjectURL(link.href), 1000);
  }
}

export default function IndustryTrends({ source, months }) {
  const [pair, setPair] = useState(["Software", "Hardware"]);
  const [month, pick] = useState(12);
  const [start, setStart] = useState(0);
  const last = months.length - 1;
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
    const end = date >= 0 ? date : last;
    const from = months.indexOf(query.get("from"));
    pick(end);
    setStart(from >= 0 && from < last && from <= end ? from : 0);
  }, [months, last]);
  const rows = pair.map((name) => ({
    name,
    ...series[name],
    trend: relative(series[name].values, start),
  }));
  const values = rows.flatMap((r) => r.trend.slice(start));
  const difference = rows[0].trend[month] - rows[1].trend[month];
  const gap = Math.abs(difference);
  const higher = rows[difference > 0 ? 0 : 1];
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
  const x = (i) => (100 * (i - start)) / (last - start);
  const query = new URLSearchParams(pair.map((name) => ["compare", name]));
  query.set("asOf", months[month]);
  if (start) query.set("from", months[start]);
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
          Compare hiring activity from the same starting month. Each industry
          starts at its own index level.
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
                {fmt(values[start])} → {fmt(values[month])} points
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
        <div className="trendPeriod">
          <label>
            From
            <select
              value={start}
              onChange={(e) => {
                const next = Number(e.target.value);
                setStart(next);
                if (next >= month) pick(last);
              }}
            >
              {months.slice(0, last).map((name, i) => (
                <option value={i} key={name}>
                  {name}
                </option>
              ))}
            </select>
          </label>
          <label>
            Through
            <select
              value={month}
              onChange={(e) => pick(Number(e.target.value))}
            >
              {months.map((name, i) => (
                <option disabled={i < start} value={i} key={name}>
                  {name}
                </option>
              ))}
            </select>
          </label>
        </div>
        <div className="trendHeader">
          <strong>
            {month === start
              ? "Baseline"
              : (gap > 0 && gap < 0.05 ? "<0.1" : gap.toFixed(1)) + " pp"}
          </strong>
          <Share path={"/?" + query + "#trends"} />
        </div>
        <p className="trendFoot" role="status">
          {month === start
            ? "Choose a later month to compare changes."
            : gap === 0
              ? "Both industries changed by the same percentage."
              : "Gap in percentage points. " +
                higher.name +
                (higher.trend[month] < 0
                  ? " declined less from "
                  : higher.trend[month] === 0
                    ? " held steady from "
                    : " had stronger growth from ") +
                months[start] +
                " to " +
                months[month] +
                "."}
        </p>
        <div
          className="trendPlot"
          aria-hidden="true"
          onClick={(e) => {
            const rect = e.currentTarget.getBoundingClientRect();
            pick(
              Math.max(
                start,
                Math.min(
                  last,
                  start +
                    Math.round(
                      ((e.clientX - rect.left) * (last - start)) / rect.width,
                    ),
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
                points={trend
                  .slice(start)
                  .map((v, j) => x(start + j) + "," + y(v))
                  .join(" ")}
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
          <span>{months[start]}</span>
          {last - start >= 2 && (
            <span>{months[Math.floor((start + last) / 2)]}</span>
          )}
          <span>{months[last]}</span>
        </div>
        <input
          type="range"
          min={start}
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
          The chart runs through {months[last]}. Move the slider to set the
          comparison and export cutoff. The index measures postings and
          recruiter searches. It doesn’t count jobs, applications or hires.
        </p>
        <button
          className="secondary"
          onClick={() => exportPeriod(rows, months, start, month, source)}
        >
          Export selected months · CSV
        </button>
      </div>
    </section>
  );
}
