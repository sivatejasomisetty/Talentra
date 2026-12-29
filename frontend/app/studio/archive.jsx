"use client";

import { useState } from "react";
import archive from "./archive.json";
import snapshot from "../benchmark/results.json";
import { matchesArchive } from "./aggregate.mjs";
import "./archive.css";

const dimensions = ["Job family", "Staffing category", "Employment type"];
const sources = [...new Set(archive.rows.map((row) => row[4]))].sort();
const reconciled = matchesArchive(snapshot, archive);
const months = [...new Set(archive.rows.map(([month]) => month))].sort();
const fmt = (n) => n.toLocaleString("en-US");
const rate = (n, d) => (d ? ((100 * n) / d).toFixed(2) + "%" : "—");
const short = (n) => (n >= 1000 ? +(n / 1000).toFixed(1) + "k" : n);
const monthName = (m) =>
  new Date(m + "-01T00:00:00Z").toLocaleDateString("en-GB", {
    month: "short",
    year: "numeric",
    timeZone: "UTC",
  });

function summarize(rows) {
  const counts = { total: 0, joined: 0 };
  for (const [, , , , , status, n] of rows) {
    counts.total += n;
    if (status === "joined") counts.joined += n;
  }
  return counts;
}

export default function Archive() {
  if (!reconciled) {
    return (
      <section>
        <h1>
          Job <em>categories.</em>
        </h1>
        <p>
          This snapshot needs a matching category extract.{" "}
          <a href="/benchmark">View the updated benchmark</a> or{" "}
          <a href="/studio?view=simulation">explore simulated categories</a>.
        </p>
      </section>
    );
  }
  return <ArchiveChart />;
}

function ArchiveChart() {
  const [dimension, group] = useState(0);
  const [period, changePeriod] = useState("");
  const [metric, show] = useState("total");
  const [selected, focus] = useState(null);
  const labels = [...new Set(archive.jobs.map((job) => job[dimension]))];
  const rows = archive.rows.filter(([month]) => !period || month === period);
  const matrix = labels.map((label) => {
    const subset = rows.filter((row) => row[dimension + 1] === label);
    const cells = sources.map((source) =>
      summarize(subset.filter((row) => row[4] === source)),
    );
    return { label, cells, all: summarize(subset) };
  });
  const peak = Math.max(
    1,
    ...matrix.flatMap((row) => row.cells.map((cell) => cell[metric])),
  );
  const included = (row) =>
    !selected ||
    (row[dimension + 1] === selected.label && row[4] === selected.source);
  const subset = archive.rows.filter(included);
  const current = summarize(rows.filter(included));
  const trend = months.map(
    (month) => summarize(subset.filter((row) => row[0] === month))[metric],
  );
  const max = Math.max(1, ...trend);
  const metricName = metric === "total" ? "Applications" : "Marked joined";
  function reset() {
    focus(null);
    changePeriod("");
    group(0);
    show("total");
  }
  function download() {
    const lines = [
      [
        "Synthetic benchmark",
        "UTC month",
        dimensions[dimension],
        "Source",
        "Applications",
        "Marked joined",
      ],
    ];
    for (const month of months) {
      if (period && month !== period) continue;
      for (const label of labels)
        for (const source of sources) {
          if (
            selected &&
            (label !== selected.label || source !== selected.source)
          )
            continue;
          const cell = summarize(
            rows.filter(
              (row) =>
                row[0] === month &&
                row[dimension + 1] === label &&
                row[4] === source,
            ),
          );
          lines.push([
            archive.version,
            month,
            label,
            source,
            cell.total,
            cell.joined,
          ]);
        }
    }
    const link = document.createElement("a");
    link.href = URL.createObjectURL(
      new Blob([lines.map((row) => row.join(",")).join("\r\n")], {
        type: "text/csv",
      }),
    );
    link.download = "talentra-synthetic-categories.csv";
    link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 1000);
  }
  return (
    <section className="archive">
      <div className="dataset">
        <span>Archive · Schema {archive.version} · Synthetic applications</span>
        <a href="/studio?view=simulation">
          Explore the seven-category simulation →
        </a>
      </div>
      <h1>
        Job <em>categories.</em>
      </h1>
      <div className="tools">
        <select
          aria-label="Group jobs by"
          value={dimension}
          onChange={(e) => {
            group(+e.target.value);
            focus(null);
          }}
        >
          {dimensions.map((name, i) => (
            <option value={i} key={name}>
              {name}
            </option>
          ))}
        </select>
        <select
          aria-label="Compare counts"
          value={metric}
          onChange={(e) => show(e.target.value)}
        >
          <option value="total">Applications</option>
          <option value="joined">Marked joined</option>
        </select>
        <select
          aria-label="Submission month"
          value={period}
          onChange={(e) => changePeriod(e.target.value)}
        >
          <option value="">All months</option>
          {months.map((m) => (
            <option key={m} value={m}>
              {monthName(m)}
            </option>
          ))}
        </select>
        <button className="secondary" onClick={reset}>
          Reset
        </button>
        <button className="secondary" onClick={download}>
          Export CSV ↓
        </button>
      </div>
      <div className="archivePlot">
        <div>
          <h2>{metricName} by source</h2>
          <p>
            Select a cell to inspect its monthly trend. Darker cells have higher
            counts.
          </p>
          <div className="archiveMatrix">
            <div className="archiveLine">
              <span className="kicker">{dimensions[dimension]}</span>
              {sources.map((source) => (
                <span key={source}>{source}</span>
              ))}
              <span>Total</span>
            </div>
            {matrix.map(({ label, cells, all }) => (
              <div key={label} className="archiveLine">
                <strong>{label}</strong>
                {cells.map((cell, i) => {
                  const source = sources[i],
                    n = cell[metric],
                    strength = Math.sqrt(n / peak);
                  const active =
                    selected?.label === label && selected.source === source;
                  const caption =
                    label +
                    " · " +
                    source +
                    " · " +
                    fmt(n) +
                    " " +
                    metricName.toLowerCase();
                  return (
                    <button
                      key={source}
                      aria-description={caption}
                      title={caption}
                      aria-pressed={active}
                      style={{
                        backgroundColor:
                          "rgba(75,62,196," +
                          (strength > 0.66
                            ? Math.max(0.83, strength)
                            : Math.min(0.49, strength)) +
                          ")",
                        color: strength > 0.66 ? "white" : "#18152c",
                      }}
                      onClick={() => focus(active ? null : { label, source })}
                    >
                      <span className="archiveContext">
                        {label} · {source} ·{" "}
                      </span>
                      <span>{fmt(n)}</span>
                      <small>{short(n)}</small>
                    </button>
                  );
                })}
                <strong title={fmt(all[metric])}>
                  <span>{fmt(all[metric])}</span>
                  <small>{short(all[metric])}</small>
                </strong>
              </div>
            ))}
          </div>
        </div>
        <aside>
          <div aria-live="polite">
            <div className="kicker">
              {selected
                ? selected.label + " / " + selected.source
                : "All jobs / All sources"}
            </div>
            <strong className="archiveCount">{fmt(current[metric])}</strong>
            <p>
              {metricName} · {period ? monthName(period) : "All months"}
            </p>
            <p className="archiveRate">
              {current.total
                ? fmt(current.joined) +
                  " of " +
                  fmt(current.total) +
                  " marked joined (" +
                  rate(current.joined, current.total) +
                  ")"
                : "No submissions for this selection."}
            </p>
          </div>
          <div
            className="archiveTrend"
            role="group"
            aria-label={metricName + " by submission month"}
          >
            {months.map((m, i) => {
              const caption =
                monthName(m) +
                " · " +
                fmt(trend[i]) +
                " " +
                metricName.toLowerCase();
              return (
                <button
                  key={m}
                  aria-pressed={period === m}
                  aria-label={caption}
                  title={caption}
                  onClick={() => changePeriod(period === m ? "" : m)}
                >
                  <i style={{ height: (100 * trend[i]) / max + "%" }} />
                </button>
              );
            })}
          </div>
          <div className="archiveEnds">
            <span>{monthName(months[0])}</span>
            <span>UTC</span>
            <span>{monthName(months.at(-1))}</span>
          </div>
        </aside>
      </div>
      <div className="archiveNotes">
        <div>
          <h3>How to read this sample</h3>
          <p>
            The generator rotates through five job titles and five sources.
            Every application marked joined comes from campus. Use this pattern
            to test filters. It cannot tell a recruiter where to spend.
          </p>
        </div>
        <div>
          <h3>What we checked</h3>
          <p>
            All {fmt(archive.checkedCells)} daily source and status counts match
            the saved PostgreSQL report. Job families use titles. Staffing and
            employment types come from separate job fields. The first and last
            months are partial.
          </p>
          <a href="/benchmark">Open the full benchmark →</a>
        </div>
      </div>
    </section>
  );
}
