"use client";
import { Acceptance, Capacity, ProviderReport } from "../gig-report";
import { day, earnings, sampleOutcomes } from "./gig-demo.mjs";
import "../hiring.css";
import "./gig-demo.css";

const time = (n) => String(n).padStart(2, "0") + ":00";
const statusText = {
  open: "Open",
  applied: "Awaiting review",
  assigned: "Reserved",
  cancelling: "Cancellation pending",
  declined: "Cancellation declined · Reserved",
  cancelled: "Cancelled",
  rejected: "Rejected",
  withdrawn: "Withdrawn",
};

function Slot({ row, worker, dispatch }) {
  const {
    id,
    status,
    name,
    start,
    end,
    places,
    reserved,
    conflicts,
    available,
  } = row;
  function button(action, title) {
    return (
      <button
        type="button"
        className="secondary"
        onClick={() => dispatch({ id, action })}
      >
        {title}
      </button>
    );
  }
  const blocked =
    conflicts.length > 0 &&
    (status === "applied" || (worker && status === "open"));
  return (
    <li data-state={blocked ? "conflict" : status} aria-label={name}>
      <div>
        <h3>{name}</h3>
        <span>
          {time(start)} – {time(end)} · {end - start} h
        </span>
      </div>
      <div aria-hidden="true" className="gigTrack">
        <span
          style={{
            left: (start - 8) * 10 + "%",
            width: (end - start) * 10 + "%",
          }}
        />
        {blocked &&
          worker &&
          conflicts.map((conflict) => (
            <i
              key={conflict.id}
              style={{
                left: (Math.max(start, conflict.start) - 8) * 10 + "%",
                width:
                  (Math.min(end, conflict.end) -
                    Math.max(start, conflict.start)) *
                    10 +
                  "%",
              }}
            />
          ))}
      </div>
      <div className="gigAction">
        <b>
          {blocked && worker && status === "open"
            ? "Schedule conflict"
            : statusText[status]}
        </b>
        {!worker && (
          <span>
            {reserved} of {places} reserved
          </span>
        )}
        {blocked &&
          worker &&
          conflicts.map((conflict) => (
            <span key={conflict.id}>
              Overlaps {conflict.name} by{" "}
              {Math.min(end, conflict.end) - Math.max(start, conflict.start)} h
            </span>
          ))}
        {blocked && !worker && status === "applied" && (
          <span>Worker unavailable</span>
        )}
        {worker &&
          status === "open" &&
          available &&
          button("apply", "Apply for shift")}
        {worker && status === "applied" && button("withdraw", "Withdraw")}
        {worker &&
          status === "assigned" &&
          button("cancel", "Request cancellation")}
        {!worker && status === "applied" && (
          <div>
            {available && button("accept", "Assign worker")}
            {button("reject", "Reject")}
          </div>
        )}
        {status === "cancelling" && (
          <div className="gigProvider">
            <span>Simulate provider reply</span>
            {button("confirm", "Confirm cancellation")}
            {button("deny", "Decline")}
          </div>
        )}
      </div>
    </li>
  );
}

export default function GigDemo({ worker, schedule, dispatch, switchTo }) {
  const { rows, hours, capacity } = day(schedule);
  const { counts, records } = sampleOutcomes(rows, worker);
  return (
    <section
      className="workbench marketplace gigSample"
      aria-label="Sample gig schedule"
    >
      <div className="kicker">Bengaluru · Friday 15 January 2027 · IST</div>
      <div className="gigHeadline">
        <h2>
          {worker ? (
            <>
              {hours} hours <em>reserved.</em>
            </>
          ) : (
            <>
              Shift <em>coverage.</em>
            </>
          )}
        </h2>
        <div className="tools">
          <button
            className="secondary"
            onClick={() => switchTo(worker ? "employer_admin" : "gig_worker")}
          >
            Switch to {worker ? "Employer admin" : "Gig worker"} sample →
          </button>
          <button
            className="secondary"
            onClick={() => dispatch({ action: "reset" })}
          >
            Reset shifts
          </button>
        </div>
      </div>
      {worker ? (
        <p>
          Apply for a shift, then switch to the employer to review it. A shift
          can start when another ends. A pending cancellation still reserves
          your time.
        </p>
      ) : (
        <Capacity data={capacity} />
      )}
      <div className="gigAxis" aria-hidden="true">
        <div />
        <div>
          {[8, 10, 12, 14, 16, 18].map((t) => (
            <span key={t}>{time(t)}</span>
          ))}
        </div>
      </div>
      <ul className="gigSchedule" aria-live="polite">
        {rows.map((row) => (
          <Slot key={row.id} row={row} worker={worker} dispatch={dispatch} />
        ))}
      </ul>
      <Acceptance data={counts} personal={worker}>
        <div className="kicker">Synthetic demo · Friday shifts only</div>
        <p role="status">
          {counts.accepted} accepted · {counts.pending} pending ·{" "}
          {counts.accepted - counts.cancelled} still reserved
        </p>
        <details className="sampleRecords">
          <summary>
            View the{" "}
            {counts.applications === 1 ? "application" : "applications"} behind
            these numbers
          </summary>
          <ul>
            {records.map(({ id, name, existing, status }) => (
              <li key={id}>
                <span>
                  {name}
                  <small>
                    {worker
                      ? "Your application"
                      : existing
                        ? "Earlier booking"
                        : "Demo worker"}
                  </small>
                </span>
                <b>
                  {status === "cancelled"
                    ? "Accepted, then cancelled"
                    : statusText[status]}
                </b>
              </li>
            ))}
          </ul>
          {!worker && (
            <p>
              The earlier inventory booking includes one other worker. It
              appears only in the employer totals.
            </p>
          )}
        </details>
      </Acceptance>
      {worker && (
        <>
          <div className="kicker">Earlier shifts · Sample provider records</div>
          <ProviderReport rows={earnings} />
        </>
      )}
      <p>Changes stay in this sample until you sign out or reload.</p>
    </section>
  );
}
