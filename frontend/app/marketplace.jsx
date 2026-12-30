"use client";
import { useEffect, useState, useRef } from "react";
import "./hiring.css";
import { Capacity, GigOutcomes, ProviderReport, when } from "./gig-report";

const label = (key) => key?.replaceAll("_", " ");
const sections = {
  gig_worker: [
    ["gigs", "Open gigs"],
    ["gigs/mine", "My applications"],
    ["gigs/outcomes", "My outcomes"],
    ["gigs/earnings", "Earnings"],
  ],
  consultant: [["consulting", "Sourcing briefs"]],
  employer: [
    ["employer/gigs", "Gig requests"],
    ["employer/gigs/outcomes", "Gig outcomes"],
  ],
};

function Options({ name, title, values }) {
  return (
    <label>
      {title}
      <select name={name}>
        {values.map((value) => (
          <option key={value} value={value}>
            {label(value)}
          </option>
        ))}
      </select>
    </label>
  );
}

function Posting({ companies, busy, submit }) {
  const reference = useRef(null);
  if (!companies.length)
    return <p>No verified employer is available for posting.</p>;
  return (
    <details>
      <summary>Post a gig</summary>
      <form
        onChange={() => {
          reference.current = null;
        }}
        onSubmit={async (e) => {
          e.preventDefault();
          const form = e.currentTarget;
          const body = Object.fromEntries(new FormData(form));
          reference.current ??= crypto.randomUUID();
          body.posting_id = reference.current;
          body.capacity = Number(body.capacity);
          for (const k of ["start_at", "end_at"])
            body[k] = new Date(body[k]).toISOString();
          if (await submit("employer/gigs", body, "Gig published.")) {
            reference.current = null;
            form.reset();
          }
        }}
      >
        <fieldset disabled={busy} className="gigFields">
          <div className="postingOptions">
            <label>
              Employer
              <select name="organisation_id" required>
                {companies.map((c) => (
                  <option value={c.id} key={c.id}>
                    {c.display_name}
                  </option>
                ))}
              </select>
            </label>
            <Options
              name="category"
              title="Service"
              values={[
                "software",
                "design",
                "operations",
                "field_work",
                "other",
              ]}
            />
            <label>
              Gig title
              <input name="title" minLength={2} maxLength={200} required />
            </label>
          </div>
          <label>
            Work description
            <textarea
              name="description"
              minLength={10}
              maxLength={5000}
              required
            />
          </label>
          <p>
            Times use your device's time zone (
            {Intl.DateTimeFormat().resolvedOptions().timeZone}).
          </p>
          <div className="postingOptions">
            <label>
              Starts
              <input name="start_at" type="datetime-local" required />
            </label>
            <label>
              Ends
              <input name="end_at" type="datetime-local" required />
            </label>
            <label>
              Workers needed
              <input
                name="capacity"
                type="number"
                min={1}
                defaultValue={1}
                required
              />
            </label>
          </div>
          <div className="postingOptions">
            <label>
              Rate per worker
              <input
                name="amount"
                type="number"
                min="0.01"
                step="0.01"
                required
              />
            </label>
            <Options
              name="currency"
              title="Currency"
              values={["INR", "USD", "GBP", "SGD", "CAD", "AUD"]}
            />
            <Options
              name="basis"
              title="Pricing"
              values={["fixed", "hourly", "daily"]}
            />
          </div>
          <button className="secondary">Publish gig</button>
        </fieldset>
      </form>
    </details>
  );
}

function Schedule({ item }) {
  return (
    item.start_at && (
      <p>
        {when(item.start_at)} – {when(item.end_at)} ·{" "}
        {Intl.DateTimeFormat().resolvedOptions().timeZone}
      </p>
    )
  );
}

function Earnings({ item }) {
  if (!item.assignment) return null;
  if (item.assignment === "cancelled" && !item.last_reconciled_at) return null;
  return (
    <div>
      <p>
        Fulfilment · {label(item.external_status) || "No provider update"}
        {item.last_reconciled_at &&
          " · Reconciled " + when(item.last_reconciled_at)}
      </p>
      {item.currency_code &&
        [
          ["Estimated", "estimated_earnings"],
          ["Projected", "projected_earnings"],
          ["Total", "total_earnings"],
        ].map(
          ([name, key]) =>
            item[key] != null && (
              <p key={key}>
                {name} · {item.currency_code} {item[key]}
              </p>
            ),
        )}
    </div>
  );
}

function WorkerDecision({ item, busy, submit }) {
  const action = item.worker_action;
  if (action === "cancellation_pending")
    return (
      <p className="gigPending">
        Cancellation requested. Your time and place remain reserved until the
        provider responds.
      </p>
    );
  if (!["cancel", "withdraw"].includes(action)) return null;
  const cancel = action === "cancel";
  return (
    <details>
      <summary>{cancel ? "Cancel shift" : "Withdraw application"}</summary>
      <p>
        {cancel
          ? "If the shift was sent to the provider, your place stays reserved until cancellation is confirmed."
          : "You cannot apply again to this shift after withdrawing."}
      </p>
      <button
        type="button"
        disabled={busy}
        className="secondary"
        onClick={() =>
          submit(
            "gigs/applications/" + item.id + "/" + action,
            {},
            ({ status }) => {
              if (status === "cancellation_pending")
                return "Cancellation sent for provider confirmation.";
              if (status === "cancelled")
                return "Shift cancelled. Your time is free.";
              if (status === "withdrawn") return "Gig application withdrawn.";
              throw Error();
            },
          )
        }
      >
        {cancel ? "Confirm cancellation" : "Confirm withdrawal"}
      </button>
    </details>
  );
}

export default function Marketplace({ user, tenant, role }) {
  const tabs = sections[role];
  const [section, select] = useState(tabs[0][0]);
  const [gig, review] = useState(null);
  const [offset, page] = useState(0);
  const [days, setDays] = useState(90);
  const [reload, refresh] = useState(0);
  const [result, show] = useState(null);
  const [busy, wait] = useState(false);
  const [message, say] = useState("");
  const route = gig ? "employer/gigs/" + gig.id + "/applications" : section;
  const headers = {
    Authorization: "Bearer " + user.access_token,
    "X-Tenant-Id": tenant,
  };
  const outcomes = route.endsWith("/outcomes");
  const requestKey = route + (outcomes ? "?days=" + days : "?offset=" + offset);
  const sameReport =
    result?.key === requestKey &&
    result.user === user &&
    result.tenant === tenant &&
    result.reload === reload;
  const current = sameReport ? result.data : null;
  const items = current?.requests ?? current;

  useEffect(() => {
    const controller = new AbortController();
    show(null);
    fetch("/api/v1/" + requestKey, {
      headers,
      cache: "no-store",
      redirect: "error",
      signal: controller.signal,
    })
      .then(async (r) => {
        if (!r.ok) throw Error();
        const data = await r.json();
        if (!Array.isArray(data?.requests ?? data)) throw Error();
        if (!controller.signal.aborted)
          show({ key: requestKey, data, user, tenant, reload });
      })
      .catch(() => {
        if (!controller.signal.aborted)
          show({ key: requestKey, error: true, user, tenant, reload });
      });
    return () => controller.abort();
  }, [requestKey, user, tenant, reload]);

  function navigate(next, selected = null, n = 0) {
    say("");
    select(next);
    review(selected);
    page(n);
  }
  async function submit(path, body, success) {
    if (busy || user.expired) return false;
    wait(true);
    say("");
    try {
      const r = await fetch("/api/v1/" + path, {
        method: "POST",
        headers: { ...headers, "Content-Type": "application/json" },
        redirect: "error",
        cache: "no-store",
        body: JSON.stringify(body),
      });
      if (!r.ok) {
        if (r.status === 409) {
          say(
            role === "consultant"
              ? "This invitation changed or closed. Check its status."
              : path === "employer/gigs"
                ? "Check the start time and whether this gig is already posted."
                : "This action is unavailable. Check the schedule, remaining places and previous applications.",
          );
          if (path !== "employer/gigs") refresh((n) => n + 1);
        } else
          say(
            r.status === 422
              ? "Check required fields, price and times. The end must follow the start."
              : "Could not complete the action. Check your access and sign-in.",
          );
        return false;
      }
      say(typeof success === "function" ? success(await r.json()) : success);
      review(null);
      page(0);
      refresh((n) => n + 1);
      return true;
    } catch {
      say("Connection lost. Refresh to check the result before retrying.");
      return false;
    } finally {
      wait(false);
    }
  }
  return (
    <section className="workbench marketplace" aria-label="Marketplace">
      <div className="tools">
        {tabs.map(([path, name]) => (
          <button
            key={path}
            disabled={busy}
            className="secondary"
            aria-pressed={section === path && !gig}
            onClick={() => navigate(path)}
          >
            {gig ? "← " : ""}
            {name}
          </button>
        ))}
        <button
          disabled={busy}
          className="secondary"
          onClick={() => {
            say("");
            refresh((n) => n + 1);
          }}
        >
          Refresh
        </button>
      </div>
      <p role="status">{busy ? "Saving…" : message}</p>
      {gig && (
        <>
          <h3>{gig.title}</h3>
          <p>
            Only eligible pending applications appear here. Acceptance reserves
            a place immediately.
          </p>
        </>
      )}
      {outcomes && (
        <div className="tools" role="group" aria-label="Gig submission window">
          {[10, 30, 90, 365].map((n) => (
            <button
              key={n}
              className="secondary"
              aria-pressed={n === days}
              onClick={() => setDays(n)}
            >
              {n} days
            </button>
          ))}
        </div>
      )}
      {sameReport && result.error ? (
        <p role="alert">
          Unable to load this view. Check your role and workspace, then refresh.
        </p>
      ) : !items ? (
        <p>Loading…</p>
      ) : outcomes ? (
        <GigOutcomes
          rows={items}
          days={days}
          personal={role === "gig_worker"}
        />
      ) : section === "gigs/earnings" ? (
        <ProviderReport rows={items} />
      ) : (
        <>
          {current.capacity && <Capacity data={current.capacity} />}
          {current.organisations && (
            <Posting
              companies={current.organisations}
              busy={busy}
              submit={submit}
            />
          )}
          {!items.length && (
            <p>
              {offset
                ? "No more records."
                : gig
                  ? "No eligible applications for this shift."
                  : "No records in this workspace yet."}
            </p>
          )}
          {items.map((item) => {
            if (gig)
              return (
                <article key={item.id}>
                  <div>
                    <h3>{item.public_name}</h3>
                    <p>{when(item.applied_at)}</p>
                    <p>{item.cover_note}</p>
                  </div>
                  <details>
                    <summary>Review assignment</summary>
                    <Schedule item={gig} />
                    {item.can_accept === false ? (
                      <p>
                        All places are reserved. You can leave this application
                        pending or reject it.
                      </p>
                    ) : (
                      <button
                        className="secondary"
                        disabled={busy}
                        onClick={() =>
                          submit(
                            route + "/" + item.id + "/accept",
                            {},
                            "Assignment confirmed.",
                          )
                        }
                      >
                        Confirm assignment
                      </button>
                    )}
                    {item.can_reject && (
                      <button
                        className="secondary"
                        disabled={busy}
                        onClick={() => {
                          if (
                            window.confirm(
                              "Reject this gig application? The worker will see the decision.",
                            )
                          )
                            submit(
                              route + "/" + item.id + "/reject",
                              {},
                              "Gig application rejected.",
                            );
                        }}
                      >
                        Reject application
                      </button>
                    )}
                  </details>
                </article>
              );
            if (role === "consultant")
              return (
                <article key={item.id}>
                  <div>
                    <b>
                      {item.status} ·{" "}
                      {item.active
                        ? "Open request"
                        : "Request closed or overdue"}
                    </b>
                    <h3>{item.job || "Sourcing request"}</h3>
                    <p>{item.brief}</p>
                    <p>
                      Target · {item.target_count}{" "}
                      {item.due_at && " · Due " + when(item.due_at)}
                    </p>
                  </div>
                  {item.status === "invited" && (
                    <div className="tools">
                      {[true, false].map((accept) => (
                        <button
                          className="secondary"
                          key={String(accept)}
                          disabled={busy || (accept && !item.active)}
                          onClick={() =>
                            submit(
                              "consulting/" + item.id + "/respond",
                              { accept },
                              accept ? "Brief accepted." : "Brief declined.",
                            )
                          }
                        >
                          {accept ? "Accept brief" : "Decline brief"}
                        </button>
                      ))}
                    </div>
                  )}
                </article>
              );
            if (section === "gigs/mine")
              return (
                <article key={item.id}>
                  <div>
                    <b>{label(item.assignment || item.status)}</b>
                    <h3>
                      {item.title || "Application · " + item.id.slice(0, 8)}
                    </h3>
                    <p>Applied {when(item.applied_at)}</p>
                    <Schedule item={item} />
                    <Earnings item={item} />
                  </div>
                  <WorkerDecision item={item} busy={busy} submit={submit} />
                </article>
              );
            return (
              <article key={item.id}>
                <div>
                  <b>
                    {label(item.category)} · {item.currency_code} {item.price}{" "}
                    {item.basis}
                  </b>
                  <h3>{item.title}</h3>
                  <Schedule item={item} />
                  <p>{item.description}</p>
                  <p>
                    {item.capacity - item.accepted_count} of {item.capacity}{" "}
                    places remaining
                    {item.status &&
                      " · " + item.status + " · " + item.pending + " pending"}
                  </p>
                  <progress
                    value={item.accepted_count}
                    max={item.capacity}
                    aria-label="Places filled"
                  />
                </div>
                {role === "employer" ? (
                  (item.available ||
                    (item.review_filled && item.pending > 0)) && (
                    <button
                      className="secondary"
                      disabled={busy}
                      onClick={() => navigate(section, item)}
                    >
                      Review workers
                    </button>
                  )
                ) : item.overlaps ? (
                  <b>Schedule conflict</b>
                ) : (
                  <details>
                    <summary>Apply for this shift</summary>
                    <form
                      onSubmit={(e) => {
                        e.preventDefault();
                        submit(
                          "gigs/" + item.id + "/applications",
                          {
                            cover_note: new FormData(e.currentTarget).get(
                              "note",
                            ),
                          },
                          "Application submitted. Check My applications for updates.",
                        );
                      }}
                    >
                      <label>
                        Note to employer
                        <textarea name="note" maxLength={3000} />
                      </label>
                      <button className="secondary" disabled={busy}>
                        Submit gig application
                      </button>
                    </form>
                  </details>
                )}
              </article>
            );
          })}
          {(offset > 0 || items.length === 25) && (
            <div className="tools">
              <button
                className="secondary"
                disabled={busy || offset === 0}
                onClick={() => navigate(section, gig, offset - 25)}
              >
                Previous
              </button>
              <button
                className="secondary"
                disabled={busy || items.length < 25}
                onClick={() => navigate(section, gig, offset + 25)}
              >
                Next
              </button>
            </div>
          )}
        </>
      )}
    </section>
  );
}
