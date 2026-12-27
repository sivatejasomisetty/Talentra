"use client";
import { useEffect, useState } from "react";
import { Mix } from "./visuals";
import { outcomes, registration } from "./campus-data.mjs";
import "./campus.css";

const fmt = (n) => n.toLocaleString("en-US");
const date = (t) =>
  new Date(t).toLocaleString(undefined, {
    dateStyle: "medium",
    timeStyle: "short",
  });
const colors = ["#5146cf", "#4476a6", "#14705f", "#dc602d", "#a8a399"];

export function CampusReport({ data }) {
  const [stage, select] = useState(""),
    [filter, setFilter] = useState("All");
  const visible = data.drives.filter(
    (d) =>
      filter === "All" ||
      registration(d, data.snapshot_at).toLowerCase() === filter.toLowerCase(),
  );
  return (
    <section className="campus" aria-label="Placement report">
      <div className="titleline">
        <h1>
          Campus <em>placements.</em>
        </h1>
      </div>
      <p className="caption">
        {data.tenant_name} · Active student permissions at{" "}
        {date(data.snapshot_at)}
      </p>
      <section className="feature">
        <div>
          <div className="kicker">Students who joined</div>
          <strong id="headline">{fmt(data.joined_students)}</strong>
          <p>
            {data.students ? (
              <>
                Of {fmt(data.students)} students sharing applications,{" "}
                <b>
                  {((100 * data.joined_students) / data.students).toFixed(1)}%
                </b>{" "}
                have at least one application marked joined.
              </>
            ) : (
              "No students are currently sharing applications with this workspace."
            )}
          </p>
          <p>
            {fmt(data.applications)} shared applications across{" "}
            {fmt(data.employers)} employer workspaces.
          </p>
        </div>
        <div>
          <h2>
            Current application <em>status.</em>
          </h2>
          <Mix
            label="Shared applications by current status"
            rows={Object.entries(data.stages).sort((a, b) => b[1] - a[1])}
            selected={stage}
            onSelect={select}
          />
          <p aria-live="polite">
            {stage
              ? fmt(data.stages[stage]) + " applications · " + stage
              : "Each application counts once. A student may have several."}
          </p>
        </div>
      </section>
      <div className="driveTitle">
        <h2>
          Placement <em>drives.</em>
        </h2>
        <div className="tools">
          <select
            aria-label="Drive status"
            value={filter}
            onChange={(e) => setFilter(e.target.value)}
          >
            {[
              "All",
              "Open",
              "Opening soon",
              "Registration ended",
              "Closed",
              "Completed",
              "Draft",
              "Cancelled",
            ].map((s) => (
              <option key={s} value={s}>
                {s === "All" ? "All drives" : s}
              </option>
            ))}
          </select>
        </div>
      </div>
      <p className="caption">
        Each assessed student appears once per drive. Placement decisions are
        recorded separately from employer joins.
      </p>
      <p className="kicker" role="status">
        {visible.length} of {data.drives.length} drives
      </p>
      {!visible.length && (
        <p>
          {data.drives.length
            ? "No drives match this status."
            : "No placement drives have been recorded."}
        </p>
      )}
      {visible.map((d) => (
        <article key={d.id} className="drive">
          <div>
            <div className="kicker">
              {d.drive_code} · {registration(d, data.snapshot_at)}
            </div>
            <h3>{d.title}</h3>
            <div>
              {d.drive_date ? date(d.drive_date) : "Drive date pending"}
            </div>
            <details>
              <summary>Dates and criteria</summary>
              <p>
                Registration opens{" "}
                {d.registration_start ? date(d.registration_start) : "—"}
                <br />
                Registration ends{" "}
                {d.registration_end ? date(d.registration_end) : "—"}
              </p>
              <p>
                Minimum CGPA {d.min_cgpa ?? "—"} · Maximum active backlogs{" "}
                {d.max_active_backlogs ?? "—"}
              </p>
            </details>
          </div>
          <div>
            {d.assessed ? (
              <>
                <strong>{fmt(d.placed)} placed</strong> of {fmt(d.assessed)}{" "}
                assessed
                <div className="driveBar" aria-hidden="true">
                  {Object.keys(outcomes).map((k, i) => (
                    <span
                      key={k}
                      style={{
                        width: (100 * d[k]) / d.assessed + "%",
                        background: colors[i],
                      }}
                    />
                  ))}
                </div>
                <div className="driveKey">
                  {Object.entries(outcomes).map(([k, label], i) => (
                    <span key={k} style={{ "--swatch": colors[i] }}>
                      {label} <b>{fmt(d[k])}</b>
                    </span>
                  ))}
                </div>
              </>
            ) : (
              <p>No assessments visible under current permissions.</p>
            )}
          </div>
        </article>
      ))}
    </section>
  );
}

export function StudentSharing({ user, children }) {
  const [links, setLinks] = useState(null),
    [status, tell] = useState(""),
    [busy, setBusy] = useState(false),
    [revision, reload] = useState(0);
  async function api(path, tenant, body, signal) {
    if (user.expired) throw Error("401");
    const res = await fetch("/api/v1/campus/" + path, {
      method: body ? "POST" : "GET",
      headers: {
        Authorization: "Bearer " + user.access_token,
        ...(tenant
          ? { "X-Tenant-Id": tenant, "Content-Type": "application/json" }
          : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
      cache: "no-store",
      redirect: "error",
      signal,
    });
    if (!res.ok) throw Error(String(res.status));
    return res.json();
  }
  useEffect(() => {
    const ctrl = new AbortController();
    api("me", null, null, ctrl.signal)
      .then((rows) => {
        if (!Array.isArray(rows)) throw Error();
        if (!ctrl.signal.aborted) setLinks(rows);
      })
      .catch(() => {
        if (!ctrl.signal.aborted) {
          setLinks([]);
          tell("Placement permissions unavailable. Refresh to check again.");
        }
      });
    return () => ctrl.abort();
  }, [revision, user]);
  function refresh() {
    setLinks(null);
    reload((r) => r + 1);
  }
  async function change(link, application, days) {
    if (!link || busy) return;
    const { university_id, university_name, grant_id, granted_at } = link;
    const prompt = application
      ? "Share this application and grant placement access to your profile at " +
        university_name +
        " for " +
        days +
        " days? This replaces this application’s expiry. Longer profile permissions stay in place."
      : "Stop placement access to your profile and all shared applications at " +
        university_name +
        "? This leaves employer applications unchanged.";
    if (!window.confirm(prompt)) return;
    setBusy(true);
    tell("Saving…");
    try {
      const result = await api(
        application ? "share/" + application : "revoke/" + grant_id,
        university_id,
        application ? { grant_id, granted_at, days } : { granted_at },
      );
      tell(
        application
          ? "Application shared until " + date(result.expires_at) + "."
          : "Placement sharing stopped.",
      );
    } catch (e) {
      tell(
        e.message === "409"
          ? "Permissions or application changed. Review the refreshed details."
          : "Could not confirm the change. Check your permissions before retrying.",
      );
    } finally {
      setBusy(false);
      refresh();
    }
  }
  const active = links?.filter((l) => l.affiliated) ?? [];
  function share(row) {
    return (
      row.stage !== "withdrawn" &&
      active.length > 0 && (
        <details className="shareApplication">
          <summary>Share with university</summary>
          <form
            className="tools"
            onSubmit={(e) => {
              e.preventDefault();
              const fields = new FormData(e.currentTarget);
              change(
                active.find(
                  (l) => l.university_id === fields.get("university"),
                ),
                row.id,
                Number(fields.get("days")),
              );
            }}
          >
            <select
              aria-label="University"
              name="university"
              required
              defaultValue=""
            >
              <option value="" disabled>
                Choose university
              </option>
              {active.map((l) => (
                <option key={l.university_id} value={l.university_id}>
                  {l.university_name}
                </option>
              ))}
            </select>
            <select name="days" aria-label="Share for">
              {[7, 30, 90].map((n) => (
                <option key={n} value={n}>
                  {n} days
                </option>
              ))}
            </select>
            <button className="secondary" disabled={busy}>
              Share application
            </button>
          </form>
        </details>
      )
    );
  }
  return (
    <>
      <section aria-label="Placement permissions" className="workbench">
        <div className="driveTitle">
          <h2>
            Placement <em>sharing.</em>
          </h2>
          <button
            className="secondary"
            disabled={busy || !links}
            onClick={() => {
              tell("");
              refresh();
            }}
          >
            Refresh permissions
          </button>
        </div>
        <div role="status">
          {status ||
            (!links
              ? "Checking permissions…"
              : !links.length
                ? "No university is linked to your student profile."
                : "")}
        </div>
        {active.length > 0 && (
          <p>
            Open My applications to share an application with your university
            for a limited time.
          </p>
        )}
        {links?.map((l) => (
          <article key={l.university_id}>
            <div>
              <h3>{l.university_name}</h3>
              <p>
                {!l.affiliated ? "Affiliation inactive · " : ""}
                {l.consent_active
                  ? "Profile access " +
                    (l.expires_at
                      ? "until " + date(l.expires_at)
                      : "without expiry")
                  : l.grant_id
                    ? "Permission expired"
                    : "Sharing off"}{" "}
                · {fmt(l.shared_applications)} shared applications
              </p>
            </div>
            {l.grant_id && (
              <button
                className="secondary"
                disabled={busy}
                onClick={() => change(l)}
              >
                Revoke placement access
              </button>
            )}
          </article>
        ))}
      </section>
      {children(share)}
    </>
  );
}
