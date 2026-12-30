"use client";
import { useState, useEffect } from "react";
import { rates, percent } from "./progression.mjs";
import { progressionCsv } from "./progression-export.mjs";
import PostingSpeed from "./posting-speed";
import "./progression.css";

const number = (n) => n.toLocaleString("en-US");
const date = (value) =>
  new Date(value).toISOString().slice(0, 19).replace("T", " ");
const hours = (n) =>
  n === null
    ? "Unavailable"
    : n > 0 && n < 0.1
      ? "<0.1 h"
      : n.toLocaleString("en-US", { maximumFractionDigits: 1 }) + " h";

function CohortSummary({ data }) {
  const { changed, median_hours, waiting, overdue, oldest_hours } =
    data.response;
  const unknown = data.submitted - changed - waiting;
  const { posted_jobs, post_applications, jobs_with_applications } =
    data.postings;
  const average = posted_jobs ? post_applications / posted_jobs : null;
  return (
    <>
      <div className="pairRates cohortSummary">
        <div>
          <h3>Median to first change</h3>
          <strong>{hours(median_hours)}</strong>
          <p>
            {number(changed)} of {number(data.submitted)} submissions changed
            status.
          </p>
          <p>
            Includes withdrawals. A status change alone cannot confirm recruiter
            contact.
          </p>
        </div>
        <div>
          <h3>Still waiting</h3>
          <strong>{number(waiting)}</strong>
          <p>Applied with no recorded change.</p>
          {waiting > 0 && (
            <>
              <div className="ageBar" aria-hidden="true">
                <span style={{ width: (100 * overdue) / waiting + "%" }} />
              </div>
              <p className={overdue ? "stageWarning" : undefined}>
                {number(overdue)} waiting over 7 days · Oldest{" "}
                {hours(oldest_hours)}
              </p>
            </>
          )}
        </div>
        <div>
          <h3>Applications per posting</h3>
          <strong>
            {average === null
              ? "Unavailable"
              : average > 0 && average < 0.01
                ? "<0.01"
                : average.toLocaleString("en-US", { maximumFractionDigits: 2 })}
          </strong>
          {posted_jobs ? (
            <>
              <p>
                {number(post_applications)} applications across{" "}
                {number(posted_jobs)} postings.
              </p>
              <p>
                {number(posted_jobs - jobs_with_applications)} with no
                applications.
              </p>
            </>
          ) : (
            <p>No jobs published in this period.</p>
          )}
        </div>
      </div>
      {unknown > 0 && (
        <p className="stageWarning" role="status">
          First change unknown for {number(unknown)} submissions. These are
          excluded from the median and waiting count.
        </p>
      )}
      <details>
        <summary>How these measures work</summary>
        <p>
          The clock starts at submission. Initial statuses and repeated entries
          for the same status do not count as changes. Waiting requires a
          recorded application in the applied stage.
        </p>
        <p>
          Postings use the recorded publication date in this period, including
          jobs since closed and excluding drafts. Only submissions on or after
          publication count toward this average. The overview uses all visible
          jobs.
        </p>
      </details>
    </>
  );
}

function ConversionChart({ pairs }) {
  const [counts, setCounts] = useState(false);
  const peak = Math.max(...pairs.map((pair) => pair.base));
  return (
    <section className="conversionChart" aria-label="Stage conversion">
      <div className="conversionHead">
        <h3>Stage conversion</h3>
        {peak > 0 && (
          <div className="tools">
            {["Conversion rate", "Application counts"].map((label, i) => (
              <button
                key={label}
                className="secondary"
                aria-pressed={counts === Boolean(i)}
                onClick={() => setCounts(Boolean(i))}
              >
                {label}
              </button>
            ))}
          </div>
        )}
      </div>
      {peak > 0 && (
        <>
          <div className="conversionKey">
            <span>Progressed</span>
            <span>No matching later event</span>
          </div>
          <p role="status">
            {counts
              ? "All bars share a scale from 0 to " +
                number(peak) +
                " applications."
              : "Each full bar represents 100% of applications that reached its starting stage."}
          </p>
        </>
      )}
      {pairs.map(({ label, base, numerator, unmatched, unpaired }) => (
        <div className="conversionRow" key={label}>
          <h4>{label}</h4>
          {base > 0 ? (
            <>
              <div className="conversionTrack" aria-hidden="true">
                <i
                  style={{
                    width: (100 * numerator) / (counts ? peak : base) + "%",
                  }}
                />
                <i
                  style={{
                    width: (100 * unmatched) / (counts ? peak : base) + "%",
                  }}
                />
              </div>
              <strong>
                {counts ? number(numerator) : percent(numerator, base)}
              </strong>
              <p>
                {number(numerator)} of {number(base)} progressed ·{" "}
                {number(unmatched)} without a matching later event
              </p>
            </>
          ) : (
            <p>No recorded starting stage.</p>
          )}
          {unpaired > 0 && (
            <p className="stageWarning">
              {number(unpaired)} reached the later stage without a matching
              earlier event.
            </p>
          )}
        </div>
      ))}
      <p>
        A missing match can reflect an open application, a skipped stage, an
        exit or incomplete history. Offer to join measures recorded joins after
        an offer. This report cannot establish acceptance rates.
      </p>
    </section>
  );
}

function downloadReport(data, tenant, days) {
  const file = new Blob([progressionCsv(data, tenant, days)], {
    type: "text/csv;charset=utf-8",
  });
  const anchor = document.createElement("a");
  anchor.href = URL.createObjectURL(file);
  anchor.download =
    "talentra-progression-" +
    days +
    "d-" +
    date(data.as_of).slice(0, 10) +
    ".csv";
  try {
    anchor.click();
  } finally {
    setTimeout(() => URL.revokeObjectURL(anchor.href), 1000);
  }
}

export default function Progression({ tenant, user, onDenied }) {
  const [request, reload] = useState({ days: 90 }),
    [result, show] = useState(null);
  const { days } = request;
  const [selected, choose] = useState(2);
  useEffect(() => {
    const stop = new AbortController();
    const signal = AbortSignal.any([stop.signal, AbortSignal.timeout(30000)]);
    show(null);
    if (user.expired) {
      onDenied();
      return;
    }
    const role = user.state.intent;
    fetch(
      "/api/v1/analytics/progression?" + new URLSearchParams({ days, role }),
      {
        headers: {
          "X-Tenant-Id": tenant,
          Authorization: "Bearer " + user.access_token,
        },
        cache: "no-store",
        redirect: "error",
        signal,
      },
    )
      .then(async (r) => {
        if (stop.signal.aborted) return;
        if ([401, 403].includes(r.status)) {
          onDenied();
          return;
        }
        if (!r.ok) throw Error();
        const data = await r.json();
        if (data.report_role !== role) throw Error("Unexpected report role");
        const pairs = rates(data, tenant, days);
        signal.throwIfAborted();
        if (user.expired) {
          onDenied();
          return;
        }
        if (
          request.exportCsv &&
          request.tenant === tenant &&
          request.user === user
        )
          downloadReport(data, tenant, days);
        show({ data, pairs, days, tenant, user, request });
      })
      .catch(() => {
        if (!stop.signal.aborted)
          show({ error: true, days, tenant, user, request });
      });
    return () => stop.abort();
  }, [tenant, user, days, request, onDenied]);
  const current =
    result?.days === days &&
    result.tenant === tenant &&
    result.user === user &&
    result.request === request;
  const data = current && result.data;
  const stage = data && data.stages[selected];
  const historyAvailable = data && data.submitted > data.missing;
  return (
    <section
      className="workbench progression"
      aria-label="Application progression"
    >
      <div className="tools">
        {[10, 30, 90, 365].map((d) => (
          <button
            key={d}
            className="secondary"
            aria-pressed={days === d}
            onClick={() => reload({ days: d })}
          >
            {d} days
          </button>
        ))}
        <button className="secondary" onClick={() => reload({ days })}>
          Refresh history
        </button>
        <button
          className="secondary"
          disabled={!data}
          onClick={() => reload({ days, exportCsv: true, tenant, user })}
        >
          Refresh and export CSV
        </button>
      </div>
      <p className="caption">
        Export checks access again and updates this view to the same snapshot.
        The file includes aggregate measures for all stages and posting
        deadlines.
      </p>
      {current && result.error ? (
        <p role="alert">
          Could not verify this report. Check your access and try a shorter
          period.
        </p>
      ) : !data ? (
        <p role="status">
          {request.exportCsv ? "Verifying export…" : "Reading status history…"}
        </p>
      ) : (
        <>
          <p>
            {number(data.submitted)} submissions · {date(data.since)} –{" "}
            {date(data.as_of)} UTC
          </p>
          <CohortSummary data={data} />
          <PostingSpeed speed={data.speed} postings={data.postings} />
          {!data.submitted ? (
            <p>No submissions in this period.</p>
          ) : (
            <>
              {data.missing > 0 && (
                <p role="status" className="stageWarning">
                  {number(data.submitted - data.missing)} of{" "}
                  {number(data.submitted)} submissions have recorded events.
                  {historyAvailable
                    ? " Stage arrivals are a recorded minimum. Missing history can affect conversions."
                    : " Stage arrivals and conversions are unavailable. Current status is still known."}
                </p>
              )}
              <div className="stageCompare">
                <div>
                  <div className="stageLegend">
                    <span>Reached stage</span>
                    <span>Currently here</span>
                  </div>
                  {data.stages.map(({ key, current, reached }, i) => (
                    <button
                      className="stageRow"
                      key={key}
                      aria-pressed={i === selected}
                      onClick={() => choose(i)}
                    >
                      <span>{key}</span>
                      <span aria-hidden="true">
                        <i
                          style={{
                            width: (100 * reached) / data.submitted + "%",
                          }}
                        />
                        <i
                          style={{
                            width: (100 * current) / data.submitted + "%",
                          }}
                        />
                      </span>
                      <strong>
                        <span aria-label="Reached">
                          {historyAvailable ? number(reached) : "—"}
                        </span>
                        <span aria-label="Current">{number(current)}</span>
                      </strong>
                    </button>
                  ))}
                </div>
                <div className="stageFocus" aria-live="polite">
                  <h3>{stage.key}</h3>
                  <strong>
                    {historyAvailable
                      ? percent(stage.reached, data.submitted)
                      : "Unavailable"}
                  </strong>
                  {historyAvailable && (
                    <p>
                      {number(stage.reached)} of {number(data.submitted)}{" "}
                      applications reached this stage.
                    </p>
                  )}
                  <p>
                    {number(stage.current)} currently here ·{" "}
                    {percent(stage.current, data.submitted)}
                  </p>
                  {historyAvailable && stage.current > stage.reached && (
                    <p className="stageWarning">
                      Current count exceeds recorded arrivals. Check event
                      coverage.
                    </p>
                  )}
                  <p>
                    Each application counts once per stage, even if it returned.
                    An application can reach several stages.
                  </p>
                </div>
              </div>
              <ConversionChart pairs={result.pairs} />
              <p>
                Each conversion counts an application once if the second stage
                follows the first, even after a return. Event IDs break
                timestamp ties. Recent applications may still be in progress.
                Each submission is counted separately, including multiple
                applications by the same person.
              </p>
            </>
          )}
        </>
      )}
    </section>
  );
}
