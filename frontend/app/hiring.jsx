"use client";
import { useEffect, useRef, useState } from "react";
import "./hiring.css";
import { PrivatePhone } from "./private-phone";
import { QueueBreakdown } from "./queue.jsx";
import { actions, validateQueue } from "./queue.mjs";

const day = (value) =>
  new Date(value).toLocaleDateString("en-GB", {
    dateStyle: "medium",
    timeZone: "UTC",
  });
const issue = (status) =>
  ({
    401: "Your session expired. Sign in again.",
    403: "This account cannot access that workspace.",
    404: "This item is no longer available.",
    409: "The record changed or the action is unavailable. Refresh before continuing.",
    422: "Check the form and workspace ID.",
    queue:
      "Application totals could not be verified. Refresh before reviewing.",
  })[status] ||
  "Service unavailable. Refresh to check the latest status before retrying.";

export function Questionnaire({ form, problem, clearProblem }) {
  const group = useRef(null);
  useEffect(() => {
    if (!problem) return;
    const inputs = [
      ...group.current.querySelectorAll("input, select, textarea"),
    ];
    const target = problem.question
      ? inputs.find((input) => input.name === "q-" + problem.question)
      : inputs[0];
    (target ?? group.current).focus();
  }, [problem]);
  return (
    <fieldset
      className="screening"
      ref={group}
      tabIndex={-1}
      aria-describedby={problem ? "screening-problem" : undefined}
      onChange={(event) => {
        if (
          problem &&
          (!problem.question || event.target.name === "q-" + problem.question)
        )
          clearProblem();
      }}
    >
      <legend>{form.title}</legend>
      {problem && (
        <p role="alert" id="screening-problem">
          {problem.message}
        </p>
      )}
      {form.required && <p>Answer at least one question in this section.</p>}
      {form.questions.map((q) => {
        const name = "q-" + q.id;
        const invalid =
          problem?.question === q.id
            ? { "aria-invalid": true, "aria-describedby": "screening-problem" }
            : {};
        const prompt = q.prompt + (q.required ? " (required)" : " (optional)");
        if (q.type === "text")
          return (
            <label key={name}>
              {prompt}
              <textarea
                {...invalid}
                name={name}
                required={q.required}
                maxLength={3000}
              />
            </label>
          );
        if (q.type === "boolean" || q.type === "single_choice")
          return (
            <label key={name}>
              {prompt}
              <select {...invalid} name={name} required={q.required}>
                <option value="">Choose an answer</option>
                {q.type === "boolean" ? (
                  <>
                    <option value="true">Yes</option>
                    <option value="false">No</option>
                  </>
                ) : (
                  q.options.map((o) => (
                    <option key={o.id} value={o.id}>
                      {o.label}
                    </option>
                  ))
                )}
              </select>
            </label>
          );
        if (q.type === "multiple_choice")
          return (
            <fieldset key={name} {...invalid}>
              <legend>{prompt} · Select all that apply</legend>
              {q.options.map((o) => (
                <label key={o.id}>
                  <input name={name} type="checkbox" value={o.id} />
                  {o.label}
                </label>
              ))}
            </fieldset>
          );
        return (
          <p key={name}>This question is unavailable. Contact the employer.</p>
        );
      })}
    </fieldset>
  );
}

function ApplicationReview({ row, path, request, saving }) {
  const [details, show] = useState(null),
    [busy, wait] = useState(false),
    [error, warn] = useState("");
  useEffect(() => {
    if (!details) return;
    const handle = setTimeout(() => show(null), 120000);
    return () => clearTimeout(handle);
  }, [details]);
  async function review() {
    if (busy || saving) return;
    if (details) {
      show(null);
      return;
    }
    warn("");
    wait(true);
    try {
      const result = await request(path + "/" + row.id + "/review", "POST", {
        row_version: row.row_version,
      });
      if (
        result.id !== row.id ||
        result.row_version !== row.row_version ||
        !Array.isArray(result.answers)
      )
        throw Error("409");
      show(result);
    } catch (e) {
      warn(issue(e.message));
    } finally {
      wait(false);
    }
  }
  return (
    <div className="answerReview">
      <button
        className="secondary"
        disabled={busy || saving}
        onClick={review}
        aria-expanded={!!details}
      >
        {busy
          ? "Checking access…"
          : details
            ? "Hide responses"
            : "Review responses"}
      </button>
      {error && <p role="alert">{error}</p>}
      {details && (
        <>
          <p>Private application · Review logged · Closes after two minutes</p>
          {!details.cover_note && !details.answers.length ? (
            <p>No cover note or screening responses.</p>
          ) : (
            <dl>
              {details.cover_note && (
                <div>
                  <dt>Cover note</dt>
                  <dd>{details.cover_note}</dd>
                </div>
              )}
              {details.answers.map((answer, i) => (
                <div key={i}>
                  <dt>{answer.prompt}</dt>
                  <dd>
                    {answer.options.length
                      ? answer.options.join(" · ")
                      : answer.type === "boolean"
                        ? answer.value === "true"
                          ? "Yes"
                          : answer.value === "false"
                            ? "No"
                            : "—"
                        : answer.value}
                  </dd>
                </div>
              ))}
            </dl>
          )}
        </>
      )}
    </div>
  );
}

function responses(forms, data) {
  const answers = [];
  for (const section of forms) {
    const before = answers.length;
    for (const q of section.questions) {
      const values = data
        .getAll("q-" + q.id)
        .map((value) => value.trim())
        .filter(Boolean);
      if (!values.length) {
        if (q.required)
          throw Object.assign(
            Error(
              "Answer the required question in " +
                section.title +
                " · " +
                q.prompt,
            ),
            { section: section.id, question: q.id },
          );
        continue;
      }
      const selection = q.type.endsWith("_choice")
        ? { options: values }
        : { value: values[0] };
      answers.push({ question_id: q.id, ...selection });
    }
    if (section.required && answers.length === before)
      throw Object.assign(
        Error("Answer at least one question in " + section.title + "."),
        { section: section.id },
      );
  }
  return answers;
}

export default function Hiring({
  user,
  recruiter,
  queueRefresh,
  tenant,
  onChanged,
  share,
  onDenied,
}) {
  const [page, setPage] = useState(recruiter ? "assigned" : "jobs"),
    [offset, skip] = useState(0);
  const [job, pick] = useState(null),
    [query, search] = useState(""),
    [revision, reload] = useState(0);
  const [result, display] = useState(null),
    [error, warn] = useState(""),
    [message, notify] = useState(""),
    [saving, save] = useState(false);
  const [focus, filter] = useState("all");
  const [problem, setProblem] = useState(null);
  const paths = {
    assigned: "/recruiter/jobs",
    jobs: "/jobs",
    profile: "/candidates/me",
    phone: "/candidates/me/phone",
    mine: "/applications/me",
    detail: "/jobs/" + job?.id,
    queue: "/recruiter/jobs/" + job?.id + "/applications",
  };
  const path =
    (page === "queue"
      ? "/recruiter/jobs/" + job.id + "/pipeline"
      : paths[page]) +
    (page === "detail" || page === "profile" || page === "phone"
      ? ""
      : "?offset=" +
        offset +
        (page === "jobs"
          ? "&q=" + encodeURIComponent(query)
          : page === "queue"
            ? "&focus=" + focus
            : ""));
  async function request(url, method, body, signal) {
    if (user.expired) throw Error("401");
    const headers = {
      Authorization: "Bearer " + user.access_token,
      ...(url === paths.profile || url === paths.phone
        ? {}
        : { "X-Tenant-Id": tenant }),
    };
    if (body) headers["Content-Type"] = "application/json";
    const response = await fetch("/api/v1" + url, {
      headers,
      method,
      cache: "no-store",
      redirect: "error",
      signal,
      body: body ? JSON.stringify(body) : undefined,
    });
    if (!response.ok) {
      // The overview and queue share a recruiter grant. A missing pipeline
      // can also mean the selected job is no longer assigned.
      if (
        recruiter &&
        !signal?.aborted &&
        ([401, 403].includes(response.status) ||
          (response.status === 404 && url.includes("/pipeline?")))
      )
        onDenied();
      throw Error(String(response.status));
    }
    return response.json();
  }
  useEffect(() => {
    const controller = new AbortController();
    // Navigation clears the page in go(). Keep unchanged review forms mounted
    // during a scheduled read. A new row version resets the form below.
    if (!recruiter) display(null);
    warn("");
    request(
      path,
      "GET",
      null,
      AbortSignal.any([controller.signal, AbortSignal.timeout(30000)]),
    )
      .then((data) => {
        if (!controller.signal.aborted)
          display(
            page === "queue"
              ? validateQueue(data, job.id, tenant, focus, offset)
              : data,
          );
      })
      .catch((e) => {
        if (!controller.signal.aborted) {
          display(null);
          warn(issue(e.message));
        }
      });
    return () => controller.abort();
  }, [path, revision, tenant, user, queueRefresh]);
  function go(name, item = null, start = 0, selected = focus) {
    setProblem(null);
    filter(name === "queue" ? selected : "all");
    display(null);
    warn("");
    notify("");
    setPage(name);
    pick(item);
    skip(start);
    reload((x) => x + 1);
  }
  async function write(url, method, body, success, next = page) {
    if (saving) return;
    save(true);
    warn("");
    notify("");
    try {
      await request(url, method, body);
      go(
        next,
        next === page ? job : null,
        next === page && page !== "queue" ? offset : 0,
      );
      notify(success);
      onChanged();
    } catch (e) {
      if (e.message !== "422") display(null);
      warn(
        page === "phone" && e.message === "422"
          ? "Check the country and international phone format."
          : page === "phone" && e.message === "409"
            ? "This contact changed or the country is unavailable. Refresh before trying again."
            : issue(e.message),
      );
    } finally {
      save(false);
    }
  }
  const entries = page === "queue" ? result?.items : result;
  const list = Array.isArray(entries);
  const more =
    list &&
    (page === "queue"
      ? offset + entries.length < result.selected
      : entries.length === 25);
  return (
    <section className="workbench" aria-label="Hiring actions">
      <div className="tools">
        {Object.entries(
          recruiter
            ? { assigned: "Assigned jobs" }
            : {
                jobs: "Find jobs",
                mine: "My applications",
                profile: "My profile",
                phone: "Private phone",
              },
        ).map(([key, label]) => (
          <button
            key={key}
            className="secondary"
            aria-pressed={page === key}
            disabled={saving}
            onClick={() => go(key)}
          >
            {label}
          </button>
        ))}
        <button
          className="secondary"
          disabled={saving}
          onClick={() => go(page, job, offset)}
        >
          Refresh
        </button>
      </div>
      <div aria-live="polite">
        {error || message || (!result ? "Loading…" : "")}
      </div>
      {page === "jobs" && (
        <form
          className="tools"
          onSubmit={(e) => {
            e.preventDefault();
            search(e.currentTarget.elements.term.value.trim());
            go("jobs");
          }}
        >
          <input
            name="term"
            aria-label="Job title or city"
            maxLength="100"
            placeholder="Job title or city"
            defaultValue={query}
          />
          <button className="secondary">Search</button>
        </form>
      )}
      {page === "queue" && <h2>{job.title}</h2>}
      {page === "queue" && result && (
        <QueueBreakdown
          report={result}
          focus={focus}
          choose={(next) => go("queue", job, 0, next)}
          busy={saving}
        />
      )}
      {list && entries.length === 0 && <p>No matching records on this page.</p>}
      {list &&
        entries.map((row) => (
          <article
            key={page === "queue" ? row.id + ":" + row.row_version : row.id}
          >
            <div>
              <h3>
                {row.title ||
                  row.headline ||
                  (page === "mine"
                    ? "Previous vacancy"
                    : "Application " + row.id.slice(0, 8))}
              </h3>
              <p>
                {row.city_name}{" "}
                {row.positions_available &&
                  row.positions_available + " positions"}{" "}
                {row.stage && <b>{row.stage}</b>}{" "}
                {row.submitted_at && " · " + day(row.submitted_at)}
              </p>
            </div>
            {page === "jobs" && (
              <button
                className="secondary"
                disabled={saving}
                onClick={() => go("detail", row)}
              >
                {row.applied ? "Applied · View" : "View job →"}
              </button>
            )}
            {page === "assigned" && (
              <button
                className="secondary"
                disabled={saving}
                onClick={() => go("queue", row)}
              >
                Review applications →
              </button>
            )}
            {page === "mine" && share?.(row)}
            {page === "mine" && actions[row.stage] && (
              <button
                className="secondary"
                disabled={saving}
                onClick={() => {
                  if (
                    window.confirm(
                      "Withdraw this application? This cannot be undone.",
                    )
                  )
                    write(
                      "/applications/" + row.id + "/withdraw",
                      "POST",
                      { row_version: row.row_version },
                      "Application withdrawn.",
                    );
                }}
              >
                Withdraw
              </button>
            )}
            {page === "queue" &&
              actions[row.stage] &&
              result.job_stage === "published" && (
                <form
                  className="tools"
                  onSubmit={(e) => {
                    e.preventDefault();
                    const stage = e.currentTarget.elements.stage.value;
                    if (
                      window.confirm(
                        "Record " +
                          stage +
                          " for application " +
                          row.id.slice(0, 8) +
                          "?",
                      )
                    )
                      write(
                        paths.queue + "/" + row.id,
                        "PATCH",
                        { stage, row_version: row.row_version },
                        "Stage updated. Refresh analytics for new totals.",
                      );
                  }}
                >
                  <select
                    name="stage"
                    aria-label="Next stage"
                    required
                    defaultValue=""
                  >
                    <option value="" disabled>
                      Select stage
                    </option>
                    {actions[row.stage].map((s) => (
                      <option key={s}>{s}</option>
                    ))}
                  </select>
                  <button className="secondary" disabled={saving}>
                    Update
                  </button>
                </form>
              )}
            {page === "queue" && row.stage !== "withdrawn" && (
              <ApplicationReview
                row={row}
                path={paths.queue}
                request={request}
                saving={saving}
              />
            )}
          </article>
        ))}
      {list && (offset > 0 || more) && (
        <div className="tools">
          <button
            className="secondary"
            disabled={saving || !offset}
            onClick={() => go(page, job, offset - 25)}
          >
            Previous
          </button>
          <span>Page {offset / 25 + 1}</span>
          <button
            className="secondary"
            disabled={saving || !more}
            onClick={() => go(page, job, offset + 25)}
          >
            Next
          </button>
        </div>
      )}
      {result && page === "detail" && (
        <div>
          <h2>{result.title}</h2>
          <p>
            {result.city_name} ·{" "}
            {result.application_deadline
              ? "Apply by " + day(result.application_deadline) + " UTC"
              : "Open deadline"}
          </p>
          <p>{result.description}</p>
          {result.applied ? (
            <p>You already applied. See My applications.</p>
          ) : result.questionnaire && !result.forms?.length ? (
            <p>
              This job requires a questionnaire. Direct submission is
              unavailable.
            </p>
          ) : (
            <form
              onSubmit={(e) => {
                e.preventDefault();
                const fields = new FormData(e.currentTarget);
                const body = { cover_note: fields.get("note") };
                try {
                  if (result.forms?.length)
                    body.answers = responses(result.forms, fields);
                } catch (err) {
                  if (err.section) setProblem(err);
                  else warn(err.message);
                  return;
                }
                write(
                  paths.detail + "/applications",
                  "POST",
                  body,
                  "Application submitted.",
                  "mine",
                );
              }}
            >
              {result.forms?.map((form) => (
                <Questionnaire
                  key={form.id}
                  form={form}
                  problem={problem?.section === form.id ? problem : null}
                  clearProblem={() => setProblem(null)}
                />
              ))}
              <label>
                Cover note (optional)
                <textarea name="note" maxLength="3000" />
              </label>
              <p>
                Your application shares your profile with the hiring
                organisation for this vacancy.
              </p>
              <button className="secondary" disabled={saving}>
                Submit application
              </button>
            </form>
          )}
        </div>
      )}
      {page === "phone" && result && (
        <PrivatePhone
          data={result}
          saving={saving}
          submit={(body, msg) => write(paths.phone, "POST", body, msg)}
        />
      )}
      {result && page === "profile" && (
        <form
          onSubmit={(e) => {
            e.preventDefault();
            write(
              paths.profile,
              "PATCH",
              Object.fromEntries(new FormData(e.currentTarget)),
              "Profile saved.",
            );
          }}
        >
          <label>
            Full name
            <input
              name="full_name"
              required
              maxLength="150"
              defaultValue={result.full_name}
            />
          </label>
          <label>
            Headline
            <input
              name="headline"
              maxLength="200"
              defaultValue={result.headline || ""}
            />
          </label>
          <label>
            Summary
            <textarea
              name="summary"
              maxLength="5000"
              defaultValue={result.summary || ""}
            />
          </label>
          <button className="secondary" disabled={saving}>
            Save profile
          </button>
        </form>
      )}
    </section>
  );
}
