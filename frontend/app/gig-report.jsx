"use client";
import { useState } from "react";
import { percent } from "./progression.mjs";
import "./gig-report.css";

export const when = (value) =>
  new Date(value).toLocaleString(undefined, {
    dateStyle: "medium",
    timeStyle: "short",
  });

export function GigOutcomes({ rows, days, personal }) {
  const data = rows[0];
  const { applications, accepted, pending, rejected, withdrawn, cancelled } =
    data ?? {};
  if (
    rows.length !== 1 ||
    data?.days !== days ||
    data.conflicts !== 0 ||
    !Number.isFinite(Date.parse(data.as_of)) ||
    ![applications, accepted, pending, rejected, withdrawn, cancelled].every(
      (n) => Number.isSafeInteger(n) && n >= 0,
    ) ||
    accepted + pending + rejected + withdrawn !== applications ||
    cancelled > accepted
  )
    return (
      <p role="alert">
        Gig outcomes could not be reconciled. Refresh or ask an administrator to
        check assignment records.
      </p>
    );
  const format = (n) => n.toLocaleString("en-US");
  return (
    <section className="gigReport" aria-label="Gig acceptance">
      <h3>
        {personal ? "Your gig" : "Workspace gig"} <em>acceptance.</em>
      </h3>
      <p>
        {personal
          ? "Your applications in this workspace"
          : "All workspace applications"}{" "}
        · Last {days} days through {when(data.as_of)}
      </p>
      {!applications ? (
        <p>No gig applications in this period. Acceptance rate unavailable.</p>
      ) : (
        <>
          <div className="gigTotals">
            <div>
              <span>Accepted</span>
              <strong>{percent(accepted, applications)}</strong>
              {format(accepted)} of {format(applications)} applications
            </div>
            <div>
              <span>Cancelled after acceptance</span>
              <strong>{percent(cancelled, accepted)}</strong>
              {accepted
                ? format(cancelled) + " of " + format(accepted) + " assignments"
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
