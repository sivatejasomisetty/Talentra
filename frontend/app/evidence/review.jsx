"use client";
import { useState } from "react";
import { useRouter } from "next/navigation";
import ReportHeader from "../report-header";
import Scorecard from "./scorecard.jsx";
import Recruiter from "./recruiter.jsx";
import Handoff from "./handoff.jsx";
import "./review.css";
const fmt = (n) => n.toLocaleString("en-US", { maximumFractionDigits: 2 });
const sum = (rows, k = 3) => rows.reduce((s, r) => s + r[k], 0);
const rate = (n, d) => (d ? ((n * 100) / d).toFixed(2) + "%" : "—");
const distinct = (rows, k) => [...new Set(rows.map((r) => r[k]))].sort();
const label = (m) =>
  new Date(m + "-01").toLocaleString("en-GB", {
    month: "short",
    year: "2-digit",
    timeZone: "UTC",
  });
function Stats({ items }) {
  return (
    <div className="benchstats">
      {items.map(([k, v]) => (
        <div key={k}>
          <small>{k}</small>
          <strong>{v}</strong>
        </div>
      ))}
    </div>
  );
}
function Matrix({ market }) {
  const [family, pick] = useState(""),
    [column, metric] = useState(3),
    [point, inspect] = useState(null);
  const rows = market.rows.filter((r) => !family || r[0] === family);
  const months = distinct(market.rows, 1),
    sources = distinct(market.rows, 2);
  const total = sum(rows);
  const cells = sources.map((s) =>
    months.map((m) =>
      sum(
        rows.filter((r) => r[1] === m && r[2] === s),
        column,
      ),
    ),
  );
  const peak = Math.max(...cells.flat(), 1);
  const names = ["Applications", "Joined", "Applied", "Rejected"];
  return (
    <section>
      <div className="tools">
        <h2>
          Where applications <em>land.</em>
        </h2>
        {Object.keys(market.jobs).length > 1 && (
          <select
            aria-label="Job family"
            value={family}
            onChange={(e) => {
              pick(e.target.value);
              inspect(null);
            }}
          >
            <option value="">All job families</option>
            {Object.keys(market.jobs)
              .sort()
              .map((k) => (
                <option key={k}>{k}</option>
              ))}
          </select>
        )}
        <select
          aria-label="Heatmap measure"
          value={column}
          onChange={(e) => {
            metric(Number(e.target.value));
            inspect(null);
          }}
        >
          {names.map((n, i) => (
            <option key={n} value={3 + i}>
              {n}
            </option>
          ))}
        </select>
      </div>
      <p className="caption">
        Submission month in UTC × source. Darker cells mean higher counts.
        Select a cell to inspect volume. Status describes the application at
        capture.
      </p>
      <div className="matrixScroll">
        <table aria-label="Application sources by month">
          <thead>
            <tr>
              <th>Source</th>
              {months.map((m) => (
                <th key={m}>{label(m)}</th>
              ))}
            </tr>
          </thead>
          <tbody>
            {sources.map((s, i) => (
              <tr key={s}>
                <th>{s}</th>
                {months.map((m, j) => {
                  const n = cells[i][j],
                    description =
                      s +
                      " · " +
                      label(m) +
                      " · " +
                      fmt(n) +
                      " " +
                      names[column - 3].toLowerCase();
                  return (
                    <td key={m}>
                      <button
                        style={{
                          background: n
                            ? "rgba(73,61,201," +
                              (0.14 + (0.86 * n) / peak) +
                              ")"
                            : "#e9e5da",
                        }}
                        aria-label={description}
                        aria-pressed={point === description}
                        onMouseEnter={() => inspect(description)}
                        onFocus={() => inspect(description)}
                        onClick={() => inspect(description)}
                      />
                    </td>
                  );
                })}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <div className="scaleCaption">
        <strong aria-live="polite">{point || "Explore a month above"}</strong>
        <span>
          0　
          <i />　{fmt(Math.max(...cells.flat(), 0))}
        </span>
      </div>
      <Stats
        items={[
          [family ? family + " applications" : "Applications", fmt(total)],
          ["Joined status", fmt(sum(rows, 4))],
          ["Joined share", rate(sum(rows, 4), total)],
          [
            "Applications per recorded job",
            !Object.keys(market.jobs).length ||
            !Object.values(market.jobs).some(Boolean)
              ? "—"
              : fmt(
                  total /
                    (family
                      ? market.jobs[family]
                      : Object.values(market.jobs).reduce((a, b) => a + b, 0)),
                ),
          ],
        ]}
      />
      <p className="caption">
        The seed correlates channel, title and status. Use this comparison to
        inspect the load. It cannot establish recruiter performance or hiring
        conversion.
      </p>
    </section>
  );
}
export default function Review({
  report,
  warning,
  enabled,
  trial,
  history,
  handoff,
}) {
  const { audit: a, market, checks, plans, modules } = report;
  const router = useRouter();
  const n = a.applications;
  const target = 5000000;
  const results = Object.entries(plans).sort(([, a], [, b]) => b.p95 - a.p95);
  return (
    <main className="shell bench proof">
      <ReportHeader view="PostgreSQL" at={report.captured} />
      <div className="tools">
        <h1>
          Database <em>evidence.</em>
        </h1>
        {handoff && (
          <a className="secondary" href="#handoff">
            Database handoff ↓
          </a>
        )}
        {enabled && (
          <button className="secondary" onClick={() => router.refresh()}>
            Refresh report ↻
          </button>
        )}
      </div>
      <p className="caption">
        {report.fresh ? "Local PostgreSQL capture" : "Saved PostgreSQL release"}{" "}
        · Synthetic scale dataset
        {report.bytes
          ? " · " + (report.bytes / 2 ** 30).toFixed(2) + " GiB database"
          : ""}
        .{" "}
        {warning &&
          "Local report unavailable or invalid. Showing the saved release."}
      </p>
      <div className="proofLoad">
        <div>
          <strong>{fmt(n)}</strong> of 5,000,000 applications
        </div>
        <b>{rate(n, target)}</b>
      </div>
      <div className="proofMeter">
        <i style={{ width: Math.min((n * 100) / target, 100) + "%" }} />
      </div>
      <Stats
        items={[
          ["Candidate profiles", fmt(a.profiles)],
          ["Distinct applicants", fmt(a.applicants)],
          ["Jobs", fmt(a.jobs)],
          ["Remaining", fmt(Math.max(target - n, 0))],
        ]}
      />
      <Scorecard key={"score-" + report.captured} report={report} />
      <Matrix key={report.captured} market={market} />
      <section className="proofSplit">
        <div>
          <h2>
            Integrity <em>checks.</em>
          </h2>
          <p className="caption">
            Whole benchmark at capture. Missing history tests for the absence of
            all status events.
          </p>
          {[
            ["Invalid candidate or tenant links", a.broken],
            ["Applications without history", a.missing],
            ["Jobs without an active team", a.unassigned],
          ].map(([k, v]) => (
            <div className="proofLine" key={k}>
              {k}
              <b>{fmt(v)}</b>
            </div>
          ))}
          <p>
            <a href="/benchmark">Open saved benchmark →</a>
          </p>
        </div>
        <div>
          <h2>
            Verification <em>log.</em>
          </h2>
          {report.run ? (
            <>
              <p className="caption">
                Local run {report.run}. Role checks call the analytics handler
                with fixture identities under database RLS. Browser
                authentication is separate.
              </p>
              {Object.entries(checks).map(([k, v]) => (
                <div key={k} className="proofLine">
                  {k.replaceAll("_", " ")}
                  <b style={{ color: v === "pass" ? "#247058" : "#a43317" }}>
                    {v}
                  </b>
                </div>
              ))}
            </>
          ) : (
            <p className="caption">
              No operator report is attached to this benchmark. The scorecard’s
              Access checks show what happened on a separate V031 demo database.
            </p>
          )}
        </div>
      </section>
      <Handoff data={handoff} />
      <Recruiter trial={trial} history={history} />
      {modules?.length > 0 && (
        <section>
          <h2>
            Demo <em>modules.</em>
          </h2>
          <p className="caption">
            Counts from the separate disposable QA fixture. Zero means the
            fixture has no matching records.
          </p>
          <div className="proofModules">
            {modules.map(([k, v]) => (
              <div key={k} className="proofLine">
                {k}
                <b>{fmt(v)}</b>
              </div>
            ))}
          </div>
        </section>
      )}
      {!!results.length && (
        <section>
          <h2>
            Query <em>latency.</em>
          </h2>
          <p className="caption">
            {results.length} of 12 queries measured in milliseconds. One warm-up
            and five runs each. Tail percentiles are estimates. Rows refer to
            the warm-up result.
          </p>
          <div className="matrixScroll">
            <table>
              <thead>
                <tr>
                  {["Query", "Rows", "p50", "p95", "p99"].map((h) => (
                    <th key={h}>{h}</th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {results.map(([k, p]) => (
                  <tr key={k}>
                    <th>{k}</th>
                    {[p.rows, p.p50, p.p95, p.p99].map((v, i) => (
                      <td key={i}>{fmt(v)}</td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>
      )}
    </main>
  );
}
