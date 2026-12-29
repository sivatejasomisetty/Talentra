"use client";
import { useState, useEffect, useRef } from "react";
import { ScreeningEditor, buildQuestions } from "./screening-editor";
import "./hiring.css";

function Choice({ name, label, options }) {
  return (
    <label>
      {label}
      <select name={name} required>
        {options.map((o) => (
          <option key={o} value={o}>
            {o.replaceAll("_", " ")}
          </option>
        ))}
      </select>
    </label>
  );
}

export default function Publishing({ tenant, user, onPublished }) {
  const [draft, edit] = useState([]),
    [formError, warn] = useState("");
  const [team, assign] = useState([]),
    [consultants, rosterConsultants] = useState([]),
    [activity, list] = useState([]),
    [status, say] = useState(""),
    [busy, wait] = useState(false);
  const [revision, refresh] = useState(0),
    [posted, confirmJob] = useState(null);
  const requestId = useRef(null);
  const prefix = "/api/v1/employer/";
  const headers = {
    Authorization: "Bearer " + user.access_token,
    "X-Tenant-Id": tenant,
  };
  useEffect(() => {
    const control = new AbortController();
    list([]);
    Promise.all(
      ["team", "activity", "consultants"].map(async (path) => {
        const r = await fetch(prefix + path, {
          headers,
          redirect: "error",
          cache: "no-store",
          signal: control.signal,
        });
        if (!r.ok) throw Error();
        return r.json();
      }),
    )
      .then(([roster, log, consulting]) => {
        if (!control.signal.aborted) {
          assign(roster);
          rosterConsultants(consulting);
          list(log);
        }
      })
      .catch(() => {
        if (!control.signal.aborted)
          say(
            "Could not load the team or recent activity. Refresh your workspace.",
          );
      });
    return () => control.abort();
  }, [tenant, user, revision]);
  async function publish(e) {
    e.preventDefault();
    if (busy || user.expired) return;
    const form = e.currentTarget;
    const body = Object.fromEntries(new FormData(form));
    warn("");
    try {
      if (draft.length) body.questions = buildQuestions(draft);
    } catch (error) {
      warn(error.message);
      return;
    }
    requestId.current ??= crypto.randomUUID();
    body.posting_id = requestId.current;
    body.positions = Number(body.positions);
    body.days = Number(body.days);
    if (!body.consultant_membership_id) delete body.consultant_membership_id;
    wait(true);
    say("");
    try {
      const r = await fetch(prefix + "jobs", {
        method: "POST",
        headers: { ...headers, "Content-Type": "application/json" },
        body: JSON.stringify(body),
        redirect: "error",
        cache: "no-store",
      });
      if (!r.ok) {
        const detail = await r.json().catch(() => null);
        if (
          detail?.error?.code === "screening_unavailable" ||
          detail?.error?.code === "screening_conflict"
        ) {
          warn(
            "The screening form could not be published. Your draft is here and the job has not been posted.",
          );
          return;
        }
        throw Error(String(r.status));
      }
      const job = await r.json();
      confirmJob(job);
      edit([]);
      requestId.current = null;
      refresh((n) => n + 1);
      onPublished();
    } catch (e) {
      say(
        e.message === "422"
          ? "Check all posting fields."
          : "Publication unconfirmed. Check recent activity before retrying the same posting.",
      );
    } finally {
      wait(false);
    }
  }
  return (
    <section className="workbench">
      <div className="tools">
        <h2>Hiring desk</h2>
        <button
          disabled={busy}
          className="secondary"
          onClick={() => {
            say("");
            refresh((n) => n + 1);
          }}
        >
          Refresh activity
        </button>
      </div>
      <div role="status">{status}</div>
      {posted ? (
        <article>
          <div>
            <h3>Published · {posted.public_id}</h3>
            <p>Recruiter assigned. Refresh the report for updated totals.</p>
            {posted.question_count > 0 && (
              <p>Screening questions published · {posted.question_count}</p>
            )}
            {posted.invited && <p>Consultant invitation created.</p>}
            <p>Employer workspace ID · {tenant}</p>
          </div>
          <button className="secondary" onClick={() => confirmJob(null)}>
            New posting
          </button>
        </article>
      ) : team.length ? (
        <details>
          <summary>Publish a job and assign a recruiter</summary>
          <form onSubmit={publish}>
            <label>
              Job title
              <input name="title" minLength="2" maxLength="200" required />
            </label>
            <label>
              Job description
              <textarea
                name="description"
                minLength="10"
                maxLength="5000"
                required
              />
            </label>
            <div className="postingOptions">
              <label>
                Company and recruiter
                <select name="membership_id" required>
                  <option value="">Choose an assignment</option>
                  {team.map((m) => (
                    <option key={m.membership_id} value={m.membership_id}>
                      {m.display_name} · {m.recruiter_reference}
                    </option>
                  ))}
                </select>
              </label>
              <label>
                City
                <input name="city" maxLength="120" required />
              </label>
              <Choice
                name="category"
                label="Hiring category"
                options={[
                  "permanent",
                  "general_staffing",
                  "professional_staffing",
                  "apprentice",
                  "campus_fresher",
                  "managed_remote",
                ]}
              />
              <Choice
                name="employment"
                label="Employment"
                options={[
                  "permanent",
                  "contract",
                  "internship",
                  "apprenticeship",
                  "temporary",
                ]}
              />
              <Choice
                name="arrangement"
                label="Work arrangement"
                options={["onsite", "remote", "hybrid"]}
              />
              <label>
                Open positions
                <input
                  type="number"
                  min="1"
                  max="10000"
                  defaultValue="1"
                  name="positions"
                  required
                />
              </label>
              <label>
                Days accepting applications
                <input
                  type="number"
                  min="1"
                  max="365"
                  defaultValue="30"
                  name="days"
                  required
                />
              </label>
            </div>
            {consultants.length > 0 && (
              <div className="postingOptions">
                <label>
                  Invite a consultant
                  <select name="consultant_membership_id">
                    <option value="">No invitation</option>
                    {consultants.map((c) => (
                      <option key={c.id} value={c.id}>
                        Consultant · {c.reference}
                      </option>
                    ))}
                  </select>
                  <p>
                    An invitation shares the job title, number of positions and
                    deadline. Candidate details stay private.
                  </p>
                </label>
              </div>
            )}
            <ScreeningEditor
              draft={draft}
              update={(value) => {
                edit(value);
                warn("");
              }}
              busy={busy}
            />
            {formError && (
              <div role="alert" className="authoringError">
                {formError}
              </div>
            )}
            <button type="submit" className="secondary" disabled={busy}>
              {busy ? "Publishing…" : "Publish and assign"}
            </button>
          </form>
        </details>
      ) : (
        <p>
          Publishing requires workspace administrator access and a mapped
          recruiter at a verified employer.
        </p>
      )}
      <details>
        <summary>Recent hiring activity · {activity.length}</summary>
        {activity.map((event, i) => (
          <article key={i}>
            <b>{event.action_code.replaceAll(".", " ").replaceAll("_", " ")}</b>
            <span>{event.resource_id}</span>
            <time>{new Date(event.occurred_at).toLocaleString()}</time>
          </article>
        ))}
      </details>
    </section>
  );
}
