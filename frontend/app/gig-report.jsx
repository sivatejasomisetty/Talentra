"use client";
import { useState } from "react";
import { percent } from "./progression.mjs";
import "./gig-report.css";

export const when = (value) =>
  new Date(value).toLocaleString(undefined, {
    dateStyle: "medium",
    timeStyle: "short",
  });

function FillTimes({ groups, days }) {
  const [choice, choose] = useState("multiple");
  const labels = { single: "One place", multiple: "Multiple places" };
  const validTime = (n, value) =>
    n
      ? Number.isFinite(value) && value >= 0 && value <= days * 24
      : value === null;
  if (
    !groups ||
    typeof groups !== "object" ||
    Array.isArray(groups) ||
    !Object.entries(groups).every(([key, row]) => {
      if (!Object.hasOwn(labels, key) || !row) return false;
      const { requests, started, filled, first_hours, full_hours, conflicts } =
        row;
      return (
        conflicts === 0 &&
        [requests, started, filled].every(
          (n) => Number.isSafeInteger(n) && n >= 0,
        ) &&
        requests > 0 &&
        filled <= started &&
        started <= requests &&
        validTime(started, first_hours) &&
        validTime(filled, full_hours) &&
        (filled !== started || !filled || first_hours <= full_hours)
      );
    })
  )
    return (
      <p role="alert">
        Fill times unavailable. Check assignment dates and reserved places.
      </p>
    );
  const key = groups[choice] ? choice : Object.keys(groups)[0];
  const row = groups[key];
  const count = (n) => n.toLocaleString("en-US");
  const hours = (n) =>
    n === null
      ? "Unavailable"
      : n > 0 && n < 0.1
        ? "<0.1 h"
        : n.toLocaleString("en-US", { maximumFractionDigits: 1 }) + " h";
  return (
    <section className="gigReport" aria-label="Time to fill">
      <div className="tools">
        <h3>
          Time to <em>fill.</em>
        </h3>
        {Object.keys(groups).length > 1 && (
          <div
            className="gigCurrencies"
            role="group"
            aria-label="Request capacity"
          >
            {Object.entries(labels).map(([id, label]) => (
              <button
                className="secondary"
                key={id}
                aria-pressed={key === id}
                onClick={() => choose(id)}
              >
                {label}
              </button>
            ))}
          </div>
        )}
      </div>
      {!row ? (
        <p>No non-cancelled requests created in this period.</p>
      ) : (
        <>
          <p>
            {labels[key]} · {count(row.requests)} requests created in the last{" "}
            {days} days, excluding cancelled requests.
          </p>
          <div className="gigTotals" aria-live="polite">
            <div>
              <span>Median to first acceptance</span>
              <strong>{hours(row.first_hours)}</strong>
              {count(row.started)} requests with an acceptance
            </div>
            <div>
              <span>Median to fill current roster</span>
              <strong>{hours(row.full_hours)}</strong>
              {count(row.filled)} requests at capacity
            </div>
            <div>
              <span>Below capacity</span>
              <strong>{count(row.requests - row.filled)}</strong>
              {count(row.requests - row.started)} without an acceptance
            </div>
          </div>
          <progress
            aria-label="Requests at capacity"
            value={row.filled}
            max={row.requests}
          />
          <div className="gigLegend">
            <span>At capacity</span>
            <b>{percent(row.filled, row.requests)}</b>
          </div>
          <details>
            <summary>How fill times are calculated</summary>
            <p>
              Both clocks start at request creation. The first acceptance still
              counts if a worker later cancels. For full requests, the second
              clock stops at the latest booking still on the roster, including
              replacements. The medians can cover different requests.
            </p>
          </details>
        </>
      )}
    </section>
  );
}

function Fulfilment({ data, personal }) {
  const {
    due,
    completed,
    due_cancelled,
    overdue,
    provider_completed,
    workers,
    repeat_workers,
  } = data;
  const format = (n) => n.toLocaleString("en-US");
  return (
    <section className="gigReport" aria-label="Gig completion">
      <h3>
        Shift <em>completion.</em>
      </h3>
      <p>
        {personal ? "Your assignments" : "Workspace assignments"} scheduled to
        end in the same {data.days} days, including those applied for earlier.
      </p>
      {!due ? (
        <p>No assignments due. Completion rate unavailable.</p>
      ) : (
        <>
          <div className="gigTotals">
            <div>
              <span>Completion rate</span>
              <strong>{percent(completed, due)}</strong>
              {format(completed)} of {format(due)} due assignments
            </div>
            <div>
              <span>Matching provider records</span>
              <strong>{percent(provider_completed, completed)}</strong>
              {completed
                ? format(provider_completed) +
                  " of " +
                  format(completed) +
                  " completions"
                : "No completions recorded"}
            </div>
            {!personal && (
              <div>
                <span>Repeat worker rate</span>
                <strong>{percent(repeat_workers, workers)}</strong>
                {workers
                  ? format(repeat_workers) +
                    " of " +
                    format(workers) +
                    " workers completed multiple shifts"
                  : "No workers with completions"}
              </div>
            )}
          </div>
          <div className="gigBreakdown" aria-hidden="true">
            {[completed, due_cancelled, overdue].map((n, i) => (
              <i key={i} style={{ width: (100 * n) / due + "%" }} />
            ))}
          </div>
          <div className="gigLegend">
            <span>Completed {format(completed)}</span>
            <span>Cancelled {format(due_cancelled)}</span>
            <span>Overdue {format(overdue)}</span>
          </div>
          {overdue > 0 && (
            <p className="gigPending">
              Check shifts still marked assigned or in progress after their
              scheduled end. Provider updates may be delayed.
            </p>
          )}
          <details>
            <summary>How completion is counted</summary>
            <p>
              Cancelled and overdue shifts stay in the denominator. A provider
              match requires a completed status reconciled between shift start
              and the report cutoff. A missing match can include work managed
              internally.
            </p>
            {!personal && (
              <p>
                Each worker with a completed shift counts once. Two or more
                completed shifts in this window qualify as repeat work.
              </p>
            )}
          </details>
        </>
      )}
    </section>
  );
}

export function GigOutcomes({ rows, days, personal }) {
  const data = rows[0];
  const { applications, accepted, pending, rejected, withdrawn, cancelled } =
    data ?? {};
  const {
    due,
    completed,
    due_cancelled,
    overdue,
    provider_completed,
    workers,
    repeat_workers,
  } = data ?? {};
  if (
    rows.length !== 1 ||
    data?.days !== days ||
    data.conflicts !== 0 ||
    !Number.isFinite(Date.parse(data.as_of)) ||
    ![
      applications,
      accepted,
      pending,
      rejected,
      withdrawn,
      cancelled,
      due,
      completed,
      due_cancelled,
      overdue,
      provider_completed,
      ...(personal ? [] : [workers, repeat_workers]),
    ].every((n) => Number.isSafeInteger(n) && n >= 0) ||
    accepted + pending + rejected + withdrawn !== applications ||
    cancelled > accepted ||
    completed + due_cancelled + overdue !== due ||
    provider_completed > completed ||
    (personal
      ? "workers" in data || "repeat_workers" in data || "fill_times" in data
      : repeat_workers > workers ||
        workers + repeat_workers > completed ||
        (completed === workers) !== (repeat_workers === 0))
  )
    return (
      <p role="alert">
        Gig outcomes could not be reconciled. Refresh or ask an administrator to
        check assignment records.
      </p>
    );
  return (
    <>
      <Acceptance data={data} personal={personal}>
        <p>
          {personal
            ? "Your applications in this workspace"
            : "All workspace applications"}{" "}
          · Last {days} days through {when(data.as_of)}
        </p>
      </Acceptance>
      <Fulfilment data={data} personal={personal} />
      {!personal && <FillTimes groups={data.fill_times} days={days} />}
    </>
  );
}

export function Acceptance({ data, personal, children }) {
  const { applications, accepted, pending, rejected, withdrawn, cancelled } =
    data;
  const format = (n) => n.toLocaleString("en-US");
  return (
    <section className="gigReport" aria-label="Gig acceptance">
      <h3>
        {personal ? "Your gig" : "Workspace gig"} <em>acceptance.</em>
      </h3>
      {children}
      {!applications ? (
        <p>No gig applications in this period. Acceptance rate unavailable.</p>
      ) : (
        <>
          <div className="gigTotals">
            <div>
              <span>Accepted</span>
              <strong>{percent(accepted, applications)}</strong>
              {format(accepted)} of {format(applications)}{" "}
              {applications === 1 ? "application" : "applications"}
            </div>
            <div>
              <span>Cancelled after acceptance</span>
              <strong>{percent(cancelled, accepted)}</strong>
              {accepted
                ? format(cancelled) +
                  " of " +
                  format(accepted) +
                  (accepted === 1 ? " assignment" : " assignments")
                : "No assignments yet"}
            </div>
          </div>
          {[
            ["Accepted", accepted],
            ["Pending", pending],
            ["Rejected", rejected],
            ["Withdrawn", withdrawn],
          ].map(([label, n]) => (
            <div className="gigOutcome" key={label}>
              <div className="gigLegend">
                <span>{label}</span>
                <b>
                  {format(n)} · {percent(n, applications)}
                </b>
              </div>
              <progress
                aria-label={label + " applications"}
                value={n}
                max={applications}
              />
            </div>
          ))}
          <p>
            Each submission counts once. Acceptance requires a matching
            assignment. Later cancellations remain in accepted totals. Pending
            applications can still change the rate.
          </p>
        </>
      )}
    </section>
  );
}

export function ProviderReport({ rows }) {
  const [choice, select] = useState("");
  if (
    rows.some(
      (row) =>
        !/^[A-Z]{3}$/.test(row?.currency_code) ||
        !row.latest ||
        !Number.isFinite(Date.parse(row.latest)),
    ) ||
    new Set(rows.map((row) => row.currency_code)).size !== rows.length
  )
    return (
      <p role="alert">
        Check the provider currencies and update times before using these
        totals.
      </p>
    );
  const data = rows.find((r) => r.currency_code === choice) ?? rows[0];
  const metrics = [
    ["total", "Total earnings"],
    ["estimated", "Estimated"],
    ["projected", "Projected"],
  ];
  if (!data) return <p>No reconciled earnings in this workspace yet.</p>;
  const valid =
    Number.isSafeInteger(data.snapshots) &&
    data.snapshots > 0 &&
    metrics.every(([key]) => {
      const count = data[key + "_count"];
      return (
        Number.isSafeInteger(count) &&
        count >= 0 &&
        count <= data.snapshots &&
        (count === 0
          ? data[key] === null
          : typeof data[key] === "string" &&
            /^\d+(\.\d{1,2})?$/.test(data[key]))
      );
    });
  return (
    <section className="gigReport" aria-label="Provider earnings">
      <div className="tools">
        <h3>
          Provider <em>earnings.</em>
        </h3>
        <div
          role="group"
          aria-label="Earnings currency"
          className="gigCurrencies"
        >
          {rows.map((r) => (
            <button
              className="secondary"
              key={r.currency_code}
              aria-pressed={r === data}
              onClick={() => select(r.currency_code)}
            >
              {r.currency_code}
            </button>
          ))}
        </div>
      </div>
      {!valid ? (
        <p role="alert">
          Earnings could not be reconciled. Refresh to check the provider
          figures.
        </p>
      ) : (
        <>
          <div className="gigTotals">
            {metrics.map(([key, title]) => (
              <div key={key}>
                <div className="kicker">{title}</div>
                <strong>
                  {data[key] === null
                    ? "—"
                    : data.currency_code +
                      " " +
                      data[key].replace(/\B(?=(\d{3})+(?!\d))/g, ",")}
                </strong>
                <span>
                  {data[key + "_count"]} of {data.snapshots}{" "}
                  {data.snapshots === 1 ? "record" : "records"} reporting
                </span>
              </div>
            ))}
          </div>
          <p>
            Latest update {when(data.latest)} · All reconciled assignments in
            this workspace. Estimates and projections are separate from total
            earnings.
          </p>
        </>
      )}
    </section>
  );
}

export function Capacity({ data }) {
  const { shifts, places, reserved } = data;
  if (
    ![shifts, places, reserved].every(
      (n) => Number.isSafeInteger(n) && n >= 0,
    ) ||
    reserved > places ||
    places < shifts ||
    Boolean(shifts) !== Boolean(places)
  )
    return (
      <p role="alert">
        Capacity totals are inconsistent. Refresh to check the latest figures.
      </p>
    );
  if (!shifts) return <p>No upcoming open or filled shifts.</p>;
  return (
    <section aria-label="Upcoming capacity" className="gigReport">
      <div className="kicker">
        Across {shifts} upcoming {shifts === 1 ? "shift" : "shifts"} · Open and
        filled
      </div>
      <h3>
        {reserved.toLocaleString()} of {places.toLocaleString()} places{" "}
        <em>reserved.</em>
      </h3>
      <progress
        value={reserved}
        max={places}
        aria-label="Reserved across all upcoming shifts"
      />
      <div className="gigLegend">
        <span>{((reserved * 100) / places).toFixed(1)}% reserved</span>
        <span>{(places - reserved).toLocaleString()} available</span>
      </div>
    </section>
  );
}
