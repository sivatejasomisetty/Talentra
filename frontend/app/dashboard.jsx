"use client";
import SourceComparison from "./source-comparison.jsx";
import Progression from "./progression.jsx";
import JobCapacity from "./job-capacity.jsx";
import JobAge from "./job-age.jsx";
import MonthlyOutcomes from "./monthly-outcomes.jsx";
import Operations from "./operations";
import Marketplace from "./marketplace";
import { CampusReport, StudentSharing } from "./campus";
import { validateCampus } from "./campus-data.mjs";
import Hiring from "./hiring";
import Publishing from "./publishing";
import Login from "./login/signin";
import WorkspacePicker from "./workspace-picker.jsx";
import { directoryChoices } from "./directory.mjs";
import { hiring, roles } from "./login/roles";
import Categories from "./studio/categories";
import { Mix, Share } from "./visuals";
import { useState, useEffect, useCallback, useLayoutEffect } from "react";
import { validateOverview } from "./data";
const fmt = (n) => n.toLocaleString("en-US", { maximumFractionDigits: 2 });
const staffViews = [...hiring, "consultant", "billing_admin"];
const colors = [
  "#5c55e8",
  "#ff6338",
  "#efad27",
  "#158b78",
  "#488ccf",
  "#c2568c",
  "#667080",
];
function Skyline({ data }) {
  const [pick, set] = useState("");
  const rows = data.applications_by_status,
    row = rows.find((r) => r.label === pick),
    m = data.metrics;
  const peak = Math.max(1, ...rows.map((r) => r.value));
  return (
    <section className="feature">
      <div aria-live="polite">
        <div className="kicker">{row?.label ?? "Applications · all time"}</div>
        <strong id="headline">{fmt(row?.value ?? m.applications)}</strong>
        <p>
          {row
            ? fmt((100 * row.value) / (m.applications || 1)) +
              "% of applications are currently in this status."
            : fmt(m.unique_applicants) +
              " distinct applicants. " +
              fmt(m.total_jobs) +
              " visible jobs. " +
              fmt(m.applications_last_30_days) +
              " applications came in over the past 30 days."}
        </p>
        {!!rows.length && (
          <button
            className="secondary"
            onClick={() => set(row ? "" : rows[0].label)}
          >
            {row ? "← All applications" : "Explore by status →"}
          </button>
        )}
      </div>
      <div className="plot">
        <div id="skyline">
          <svg
            aria-hidden="true"
            viewBox={"0 0 " + Math.max(100, 100 * rows.length) + " 270"}
          >
            {rows.map((r, i) => {
              const n = Math.max(
                r.value ? 1 : 0,
                Math.round((r.value * 21) / peak),
              );
              return (
                <g
                  key={r.label}
                  transform={"translate(" + (50 + i * 100) + " 249)"}
                  color={colors[i % 7]}
                  opacity={!row || pick === r.label ? 1 : 0.25}
                  onClick={() => set(r.label)}
                >
                  {Array.from({ length: n }, (_, j) => (
                    <g key={j} transform={"translate(0 " + -10 * j + ")"}>
                      <path
                        fill="currentColor"
                        d="M-34 -9L0 3 34 -9V0L0 12 -34 0Z"
                      />
                      <path opacity=".24" d="M0 3L34 -9V0L0 12Z" />
                      <path fill="currentColor" d="M-34 -9L0 -21 34 -9 0 3Z" />
                      <path
                        fill="white"
                        opacity=".28"
                        d="M-34 -9L0 -21 34 -9 0 3Z"
                      />
                    </g>
                  ))}
                  <text y={-23 - n * 10} textAnchor="middle">
                    {fmt(r.value)}
                  </text>
                  <rect
                    fill="transparent"
                    x="-49"
                    y="-249"
                    width="98"
                    height="265"
                  />
                </g>
              );
            })}
          </svg>
        </div>
        <div id="stage-list">
          {rows.map((r, i) => (
            <button
              key={r.label}
              style={{ "--color": colors[i % 7] }}
              aria-pressed={pick === r.label}
              onClick={() => set(r.label)}
            >
              {r.label}
            </button>
          ))}
        </div>
      </div>
    </section>
  );
}
function Sources({ data }) {
  const [selected, channel] = useState("");
  const [recent, period] = useState(false),
    [sort, order] = useState("value");
  const rows = data.applications_by_source
    .map((r) =>
      recent
        ? {
            label: r.label,
            value: r.recent,
            joined: r.recent_joined,
            aged_applied: r.recent_aged_applied,
          }
        : r,
    )
    .filter((r) => r.value)
    .sort((a, b) => b[sort] - a[sort]);
  const total = (k) => rows.reduce((s, r) => s + r[k], 0);
  const active = rows.find((r) => r.label === selected);
  return (
    <section id="channels">
      <div className="tools">
        <h2>
          Applications <em>by source.</em>
        </h2>
        <select
          aria-label="Submission period"
          onChange={(e) => {
            period(e.target.value === "recent");
            channel("");
          }}
        >
          <option>All submissions</option>
          <option value="recent">Last 30 days</option>
        </select>
        <select
          aria-label="Rank sources"
          onChange={(e) => order(e.target.value)}
        >
          <option value="value">Most applications</option>
          <option value="joined">Most joined</option>
          <option value="aged_applied">Largest backlog</option>
        </select>
      </div>
      {!!rows.length && (
        <Mix
          label="Application share by source"
          rows={rows.map((r) => [r.label, r.value])}
          selected={active?.label ?? ""}
          onSelect={channel}
        />
      )}
      {!!rows.length && (
        <div className="source-grid">
          <div>
            <div className="kicker">Still applied · over 7 days old</div>
            <strong id="aging">
              {fmt(active?.aged_applied ?? total("aged_applied"))}
            </strong>
          </div>
          <p>
            {active?.label || "All sources"} ·{" "}
            {fmt(active?.value ?? total("value"))} applications,{" "}
            {fmt(active?.joined ?? total("joined"))} currently marked joined.
          </p>
        </div>
      )}
      <SourceComparison rows={rows} selected={selected} onSelect={channel} />
    </section>
  );
}

function Details({ data, view }) {
  const [months, period] = useState(12);
  const m = data.metrics;
  const metrics = [
    ...(m.registered_candidates === null
      ? []
      : [["Active affiliations", m.registered_candidates]]),
    ["Published jobs", m.published_jobs],
    ["Applications", m.applications],
    ["Unique applicants", m.unique_applicants],
    [
      "Applications per visible job",
      m.total_jobs ? m.applications_per_job : null,
    ],
    ["Applicants who joined", m.unique_joined_applicants],
    ["Applications marked joined", m.joined],
    ["Applications · last 30 days", m.applications_last_30_days],
    ["Median days to first join", m.median_days_to_join],
  ];
  const series = [
    ["Applications", data.applications_by_month],
    ["New active affiliations", data.registrations_by_month],
    ["Employment", data.jobs_by_employment_type],
    ["Job categories", data.jobs_by_category],
    ["Top 10 locations", data.jobs_by_city],
    ["Job status", data.jobs_by_status],
    ["Top 10 required skills", data.top_skills_in_demand],
  ];
  return (
    <>
      <section hidden={view !== "overview"}>
        <h2>
          {data.report_role === "recruiter"
            ? "Assigned job totals"
            : "Workspace totals"}
        </h2>
        <div className="grid metrics">
          {metrics.map(([label, value]) => (
            <div className="metric-card" key={label}>
              <div className="metric-label">{label}</div>
              <div className="metric-value">
                {value == null ? "—" : fmt(value)}
              </div>
            </div>
          ))}
        </div>
        {data.data_quality.applications_missing_status_history > 0 && (
          <p role="status">
            {fmt(data.data_quality.applications_missing_status_history)}{" "}
            applications lack history. Time-to-join figures may be incomplete.
          </p>
        )}
      </section>
      <section hidden={view !== "activity" && view !== "demand"}>
        <div id="activity" className="tools">
          <h2>
            {view === "activity" ? "Monthly activity" : "Job mix & skills"}
          </h2>
          <select
            hidden={view !== "activity"}
            value={months}
            aria-label="Monthly series"
            onChange={(e) => period(Number(e.target.value))}
          >
            {[12, 6, 3].map((n) => (
              <option key={n} value={n}>
                {n} months
              </option>
            ))}
          </select>
        </div>
        {view === "activity" && (
          <MonthlyOutcomes
            key={months}
            rows={data.category_months}
            snapshot={data.snapshot_at}
            span={months}
          />
        )}
        <div className="grid charts">
          {series.map(([title, values], i) => {
            if (i === 1 && m.registered_candidates === null) return null;
            if (i < 2 !== (view === "activity")) return null;
            const date = new Date(data.snapshot_at);
            const rows =
              i < 2
                ? Array.from({ length: months }, (_, k) => {
                    const label = new Date(
                      Date.UTC(
                        date.getUTCFullYear(),
                        date.getUTCMonth() - months + k + 1,
                        1,
                      ),
                    ).toLocaleDateString("en-US", {
                      month: "short",
                      year: "numeric",
                      timeZone: "UTC",
                    });
                    return {
                      label,
                      value:
                        values.find(
                          (r) => r.label.replace("Sept ", "Sep ") === label,
                        )?.value ?? 0,
                    };
                  })
                : values;
            const max = Math.max(1, ...rows.map((r) => r.value));
            return (
              <article className="chart-card" key={title}>
                <h2>{title}</h2>
                {!rows.length && "No data"}
                {rows.map((r) => (
                  <div key={r.label} className="comparison-row">
                    <span>{r.label}</span>
                    <div>
                      <i style={{ width: (r.value * 100) / max + "%" }} />
                    </div>
                    <output>{fmt(r.value)}</output>
                  </div>
                ))}
              </article>
            );
          })}
        </div>
      </section>
      {view === "jobs" && <JobCapacity jobs={data.top_jobs_by_applications} />}
    </>
  );
}
const pages = {
  overview: [
    "Hiring",
    "pulse.",
    "Select a status to see its share of applications.",
  ],
  progression: [
    "Stage",
    "progression.",
    "Compare recorded milestones with current status for the same submissions.",
  ],
  sources: [
    "Hiring",
    "sources.",
    "Compare application volume, joins and the backlog by channel.",
  ],
  activity: [
    "Monthly",
    "activity.",
    "Compare submissions with new active workspace affiliations.",
  ],
  demand: [
    "Talent",
    "demand.",
    "Explore published roles and requested skills. Job status includes closed roles.",
  ],
  jobs: ["Top", "jobs.", "Search the most applied-to roles by title or city."],
};
function TeamLinks({ tenant }) {
  const [role, choose] = useState("candidate");
  return (
    <details className="gigDesk">
      <summary>Share workspace access links</summary>
      <p>
        Choose the recipient’s view. The link selects a workspace and role at
        sign-in. It grants no permissions.
      </p>
      <div className="tools">
        <select
          aria-label="Recipient view"
          value={role}
          onChange={(event) => choose(event.target.value)}
        >
          {roles
            .filter(([key]) => key !== "platform_admin")
            .map(([key, title]) => (
              <option key={key} value={key}>
                {title}
              </option>
            ))}
        </select>
        <Share
          key={role}
          path={
            "/login#join?" + new URLSearchParams({ workspace: tenant, role })
          }
        />
      </div>
    </details>
  );
}

async function readWorkspace(tenant, user, signal) {
  if (user.expired) throw Error();
  const role = user.state?.intent;
  const placement = role === "placement_officer";
  const result = await fetch(
    placement
      ? "/api/v1/campus/overview"
      : "/api/v1/analytics/overview?" + new URLSearchParams({ role }),
    {
      headers: {
        Authorization: "Bearer " + user.access_token,
        "X-Tenant-Id": tenant,
      },
      cache: "no-store",
      redirect: "error",
      signal: signal
        ? AbortSignal.any([signal, AbortSignal.timeout(30000)])
        : AbortSignal.timeout(30000),
    },
  );
  if (!result.ok) throw Error();
  const body = await result.json();
  if (placement) validateCampus(body);
  else validateOverview(body, role);
  if (user.expired || body.tenant_id !== tenant) throw Error();
  return body;
}

function Reports({ data, user, onDenied, onVerified, minutes, setMinutes }) {
  const [view, setView] = useState("overview");
  useEffect(() => {
    const change = () => {
      const key = location.hash.slice(1);
      setView(
        Object.hasOwn(pages, key) && (user || key !== "progression")
          ? key
          : "overview",
      );
    };
    change();
    window.addEventListener("hashchange", change);
    return () => window.removeEventListener("hashchange", change);
  }, []);
  const [heading, accent, subtitle] = pages[view];
  // Demand and Progression have separate verification and export flows.
  const paused = view === "demand" || view === "progression";
  useLayoutEffect(() => {
    if (!minutes || paused) return;
    // A verified response replaces data and schedules the next read. A slow
    // request never overlaps another tick, even after returning to the tab.
    const request = new AbortController();
    const due = Date.now() + minutes * 60000;
    let timer,
      started = false;
    async function check() {
      clearTimeout(timer);
      if (started || document.hidden || request.signal.aborted) return;
      const delay = due - Date.now();
      if (delay > 0) {
        timer = setTimeout(check, delay);
        return;
      }
      started = true;
      try {
        const fresh = await readWorkspace(data.tenant_id, user, request.signal);
        if (!request.signal.aborted) onVerified(fresh, true);
      } catch {
        if (!request.signal.aborted) onDenied();
      }
    }
    document.addEventListener("visibilitychange", check);
    check();
    return () => {
      request.abort();
      clearTimeout(timer);
      document.removeEventListener("visibilitychange", check);
    };
  }, [data, user, minutes, paused, onVerified, onDenied]);
  return (
    <>
      <nav className="sections" aria-label="Hiring reports">
        {Object.keys(pages).map(
          (key, i) =>
            (key !== "progression" || user) && (
              <a
                key={key}
                href={"#" + key}
                aria-current={view === key ? "page" : undefined}
              >
                {
                  [
                    "Overview",
                    "Progression",
                    "Sources",
                    "Activity",
                    "Demand",
                    "Top jobs",
                  ][i]
                }
              </a>
            ),
        )}
      </nav>
      <div className="titleline">
        <h1>
          {heading} <em>{accent}</em>
        </h1>
      </div>
      <div className="tools">
        <label className="kicker" htmlFor="reportInterval">
          Report refresh
        </label>
        <select
          id="reportInterval"
          value={minutes}
          disabled={paused}
          onChange={(e) => setMinutes(Number(e.target.value))}
        >
          <option value={0}>Manual</option>
          <option value={1}>Every minute</option>
          <option value={5}>Every 5 minutes</option>
        </select>
        <span className="caption" role="status">
          {paused
            ? "Scheduled refresh pauses on Demand and Progression."
            : minutes
              ? data.report_role === "recruiter"
                ? "Reports and assigned jobs update while this tab is visible."
                : "Reports update while this tab is visible."
              : data.report_role === "recruiter"
                ? "Reports update when you change a stage."
                : "Reports update when you publish a job."}
        </span>
      </div>
      <div className="tools">
        <p className="intro">
          {view === "activity" && data.report_role === "recruiter"
            ? "Monthly submissions to your assigned jobs."
            : subtitle}
        </p>
        <Share
          path={
            "/login#" +
            view +
            "?" +
            new URLSearchParams({
              workspace: data.tenant_id,
              role: data.report_role,
            })
          }
        />
      </div>
      {view === "overview" && <Skyline data={data} />}
      <div hidden={view !== "sources"}>
        <Sources data={data} />
      </div>
      {view === "demand" && (
        <>
          {data.open_job_age ? (
            <JobAge
              age={data.open_job_age}
              published={data.metrics.published_jobs}
              bands={data.open_job_age.bands}
              asOf={new Date(data.snapshot_at)
                .toISOString()
                .slice(0, 16)
                .replace("T", " ")}
            />
          ) : (
            <p>Open job ages are unavailable for this report.</p>
          )}
          <Categories
            rows={data.category_months}
            report={data}
            verify={(signal) => readWorkspace(data.tenant_id, user, signal)}
            onDenied={onDenied}
            onVerified={onVerified}
          />
        </>
      )}
      {view === "progression" && user ? (
        <Progression user={user} tenant={data.tenant_id} onDenied={onDenied} />
      ) : (
        <Details data={data} view={view} />
      )}
    </>
  );
}
export default function Dashboard() {
  const [candidateScope, openScope] = useState("");
  const [intent, setIntent] = useState("");
  const [workspace, chooseWorkspace] = useState("");
  const [directory, setDirectory] = useState(null);
  const [snapshot, setSnapshot] = useState(null),
    [message, say] = useState(""),
    [manager, configure] = useState(null),
    [user, signIn] = useState(null),
    [busy, loading] = useState(false);
  const data = snapshot?.data;
  const show = useCallback((body) => {
    setSnapshot(body && { tenant: body.tenant_id, data: body });
  }, []);
  const acceptReport = useCallback(
    (body, scheduled = false) => {
      setSnapshot((current) =>
        current === snapshot
          ? {
              ...current,
              data: body,
              queueRefresh: scheduled
                ? (current.queueRefresh ?? 0) + 1
                : current.queueRefresh,
            }
          : current,
      );
    },
    [snapshot],
  );
  // A history restore can resume a frozen document with an old in-memory
  // identity. Never redisplay that document after the user navigates away.
  useEffect(() => {
    if (!user) return;
    function hide(event) {
      if (event.persisted) document.documentElement.hidden = true;
    }
    function resume(event) {
      if (event.persisted || user.expired) location.replace("/login");
    }
    function visible() {
      if (document.visibilityState === "visible" && user.expired)
        location.replace("/login");
    }
    window.addEventListener("pagehide", hide);
    window.addEventListener("pageshow", resume);
    document.addEventListener("visibilitychange", visible);
    return () => {
      window.removeEventListener("pagehide", hide);
      window.removeEventListener("pageshow", resume);
      document.removeEventListener("visibilitychange", visible);
    };
  }, [user]);
  useEffect(() => {
    let disposed = false;
    const callback = /[&#](code|error)=/.test(location.hash);
    const url = location.href;
    if (callback) show(null);
    async function start() {
      const response = await fetch("/auth/browser", { cache: "no-store" });
      if (!response.ok) throw Error();
      const config = await response.json();
      if (!config.client_id) throw Error();
      const oidc = await import("oidc-client-ts");
      if (disposed) return;
      const auth = new oidc.UserManager({
        authority: config.authority,
        client_id: config.client_id,
        redirect_uri: location.origin + "/",
        scope: "openid",
        response_type: "code",
        response_mode: "fragment",
        automaticSilentRenew: false,
        extraQueryParams: { audience: config.audience },
        stateStore: new oidc.WebStorageStateStore({ store: sessionStorage }),
        userStore: new oidc.WebStorageStateStore({
          store: new oidc.InMemoryWebStorage(),
        }),
      });
      configure(auth);
      if (callback) {
        history.replaceState(null, "", "/");
        const session = await auth.signinRedirectCallback(url);
        auth.events.addAccessTokenExpired(() => location.replace("/"));
        if (disposed) return;
        setIntent(session.state?.intent || "");
        signIn(session);
        const { workspace: tenant, report } = session.state || {};
        if (!tenant && staffViews.includes(session.state?.intent)) {
          await discover(session);
        } else if (
          /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(tenant || "")
        ) {
          const id = tenant.toLowerCase();
          if (
            hiring.includes(session.state?.intent) &&
            (report === "join" || Object.hasOwn(pages, report))
          ) {
            history.replaceState(
              null,
              "",
              "/#" + (report === "join" ? "overview" : report),
            );
            chooseWorkspace(id);
            await fetchWorkspace(id, session);
          } else if (
            report === "join" &&
            [
              "candidate",
              "student",
              "consultant",
              "gig_worker",
              "billing_admin",
            ].includes(session.state?.intent)
          ) {
            chooseWorkspace(id);
            openScope(id);
          }
        }
      }
    }
    start().catch(() => {
      if (!disposed)
        say("Sign-in unavailable. Check the workspace connection.");
    });
    return () => {
      disposed = true;
    };
  }, []);
  async function openWorkspace(id, session) {
    chooseWorkspace(id);
    show(null);
    say("");
    if (hiring.includes(session.state.intent))
      await fetchWorkspace(id, session);
    else openScope(id);
  }
  async function discover(session) {
    show(null);
    openScope("");
    chooseWorkspace("");
    say("");
    setDirectory({ status: "pending", items: [] });
    try {
      if (session.expired) throw Error();
      const params = new URLSearchParams({ role: session.state.intent });
      const response = await fetch("/api/v1/me/workspaces?" + params, {
        headers: { Authorization: "Bearer " + session.access_token },
        cache: "no-store",
        redirect: "error",
        signal: AbortSignal.timeout(12000),
      });
      if (!response.ok) throw Error();
      const items = directoryChoices(await response.json());
      if (session.expired) throw Error();
      setDirectory(items === null ? null : { status: "ready", items });
      if (items?.length === 1) await openWorkspace(items[0].id, session);
    } catch {
      setDirectory({ status: "failed", items: [] });
    }
  }
  async function load(event) {
    event.preventDefault();
    setDirectory(null);
    const tenant = new FormData(event.currentTarget)
      .get("workspace")
      .trim()
      .toLowerCase();
    await fetchWorkspace(tenant, user);
  }
  const clearReport = useCallback(() => {
    show(null);
    setDirectory((previous) =>
      previous ? { status: "denied", items: [] } : null,
    );
    say("Could not open this workspace. Check membership and sign-in.");
  }, [show]);
  // Drop aggregates on a confirmed write. Preserve the action panel while
  // the server rechecks access. A newer write supersedes an in-flight read.
  function refreshAfterWrite() {
    setSnapshot((current) =>
      current && current.tenant === snapshot.tenant
        ? { ...current, data: null, refreshing: true }
        : current,
    );
  }
  useEffect(() => {
    if (!snapshot?.refreshing) return;
    const request = new AbortController();
    readWorkspace(snapshot.tenant, user, request.signal)
      .then((body) => {
        if (!request.signal.aborted)
          setSnapshot((current) =>
            current === snapshot
              ? { ...current, data: body, refreshing: false }
              : current,
          );
      })
      .catch(() => {
        if (request.signal.aborted) return;
        clearReport();
        say(
          "Change saved. Could not open this workspace. Check access before making another change.",
        );
      });
    return () => request.abort();
  }, [snapshot, user, clearReport]);
  async function fetchWorkspace(tenant, user) {
    show(null);
    loading(true);
    say("Loading workspace…");
    try {
      const body = await readWorkspace(tenant, user);
      show(body);
      say("");
    } catch {
      clearReport();
    } finally {
      loading(false);
    }
  }
  if (!user)
    return (
      <Login
        ready={!!manager}
        message={message}
        start={(intent) =>
          manager.signinRedirect({
            prompt: "login",
            state: {
              intent,
              report: location.hash.slice(1).split("?")[0],
              workspace: new URLSearchParams(location.hash.split("?")[1]).get(
                "workspace",
              ),
            },
          })
        }
      />
    );
  const applicant = ["candidate", "student"].includes(intent);
  const jobs = (share) =>
    candidateScope && (
      <Hiring
        key={candidateScope}
        user={user}
        tenant={candidateScope}
        share={share}
        onChanged={() => {}}
      />
    );
  const billing = intent === "billing_admin";
  const manual =
    !directory || (directory.status !== "pending" && !directory.items.length);
  const specialist = ["gig_worker", "consultant"].includes(intent);
  const workspaceLabel = {
    candidate: "Candidate",
    student: "Student",
    gig_worker: "Gig worker",
    consultant: "Consultant",
    billing_admin: "Billing",
  }[intent];
  return (
    <main className="shell">
      <header className="topbar">
        <a className="wordmark" href="#top">
          <svg width="32" height="32" viewBox="0 0 32 32" aria-hidden="true">
            <path fill="#fa5426" d="M1 3h30v8H20v18h-8V11H1z" />
            <path
              d="M1 13h9v9a9 9 0 0 1-9-9m30 0h-9v9a9 9 0 0 0 9-9"
              fill="currentColor"
            />
          </svg>
          talentra
        </a>
        {data && (
          <span className="report-badge">
            {intent === "recruiter" ? "Assigned jobs only" : "Workspace"} ·{" "}
            {new Date(data.snapshot_at).toLocaleString()}
          </span>
        )}
        {user && (
          <button className="secondary" onClick={() => location.replace("/")}>
            End local session
          </button>
        )}
      </header>
      {staffViews.includes(intent) && (
        <WorkspacePicker
          directory={directory}
          selected={workspace}
          busy={busy}
          onSelect={(id) => openWorkspace(id, user)}
          retry={() => discover(user)}
          refresh={
            hiring.includes(intent)
              ? () => fetchWorkspace(workspace, user)
              : null
          }
        />
      )}
      {user && (applicant || specialist || billing) && (
        <>
          <div className="titleline">
            <h1>
              {workspaceLabel} <em>workspace.</em>
            </h1>
          </div>
          {manual && (
            <>
              <p className="caption">
                {billing
                  ? "Enter your workspace ID to review billing activity and licence usage."
                  : intent === "consultant"
                    ? "Use the workspace ID from your invitation to review sourcing briefs."
                    : intent === "gig_worker"
                      ? "Enter the employer’s workspace ID to see open gigs, applications and assignments."
                      : "Use the workspace ID from the employer’s invitation. Jobs and applications are scoped to that organisation."}
              </p>
              <form
                className="tools"
                onSubmit={(e) => {
                  e.preventDefault();
                  setDirectory(null);
                  openScope(workspace.toLowerCase());
                }}
              >
                <input
                  aria-label={
                    billing ? "Billing workspace ID" : "Employer workspace ID"
                  }
                  placeholder={
                    billing ? "Billing workspace ID" : "Employer workspace ID"
                  }
                  required
                  pattern="[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"
                  value={workspace}
                  onChange={(e) => {
                    openScope("");
                    chooseWorkspace(e.target.value.trim());
                  }}
                />
                <button className="secondary">
                  {billing
                    ? "Open billing"
                    : intent === "gig_worker"
                      ? "Open gigs"
                      : intent === "consultant"
                        ? "Open briefs"
                        : "Open jobs"}
                </button>
              </form>
            </>
          )}
          {candidateScope && billing && (
            <Operations
              key={candidateScope}
              user={user}
              tenant={candidateScope}
            />
          )}
          {candidateScope && specialist && (
            <Marketplace
              key={candidateScope}
              tenant={candidateScope}
              role={intent}
              user={user}
            />
          )}
          {applicant &&
            (intent === "student" ? (
              <StudentSharing user={user}>{jobs}</StudentSharing>
            ) : (
              jobs()
            ))}
        </>
      )}
      {user && intent === "platform_admin" && (
        <>
          <div className="titleline">
            <h1>
              Platform <em>checks.</em>
            </h1>
          </div>
          <Operations user={user} platform />
        </>
      )}
      {user && hiring.includes(intent) && !snapshot && (
        <div className="titleline">
          <h1>
            {intent === "placement_officer" ? "Placement" : "Hiring"}{" "}
            <em>workspace.</em>
          </h1>
        </div>
      )}
      {user && hiring.includes(intent) && manual && (
        <form className="tools" onSubmit={load}>
          <input
            name="workspace"
            value={workspace}
            onChange={(e) => {
              chooseWorkspace(e.target.value);
              show(null);
            }}
            required
            placeholder="Workspace ID"
            aria-label="Workspace ID"
            readOnly={busy}
          />
          <button className="secondary" disabled={busy}>
            {busy ? "Loading…" : data ? "Refresh data" : "Load workspace"}
          </button>
        </form>
      )}
      <div role="status">
        {snapshot?.refreshing
          ? intent === "recruiter"
            ? "Stage saved. Updating hiring reports…"
            : "Job published. Updating hiring reports…"
          : message}
      </div>
      {user && snapshot && intent === "recruiter" && (
        <Hiring
          key={"queue-" + snapshot.tenant}
          recruiter
          onDenied={clearReport}
          user={user}
          tenant={snapshot.tenant}
          queueRefresh={snapshot.queueRefresh}
          onChanged={refreshAfterWrite}
        />
      )}
      {user &&
        snapshot &&
        ["tenant_admin", "employer_admin"].includes(intent) && (
          <Publishing
            onPublished={refreshAfterWrite}
            key={"publish-" + snapshot.tenant}
            user={user}
            tenant={snapshot.tenant}
          />
        )}
      {user &&
        snapshot &&
        ["tenant_admin", "employer_admin"].includes(intent) && (
          <details className="gigDesk" key={"gigs-" + snapshot.tenant}>
            <summary>Manage gigs and assignments</summary>
            <Marketplace user={user} tenant={snapshot.tenant} role="employer" />
          </details>
        )}
      {user && snapshot && intent === "tenant_admin" && (
        <details className="gigDesk" key={"billing-" + snapshot.tenant}>
          <summary>Billing and licence usage</summary>
          <Operations user={user} tenant={snapshot.tenant} />
        </details>
      )}
      {user &&
        snapshot &&
        ["tenant_admin", "employer_admin"].includes(intent) && (
          <TeamLinks
            key={"links-" + snapshot.tenant}
            tenant={snapshot.tenant}
          />
        )}
      {data &&
        (intent === "placement_officer" ? (
          <CampusReport key={data.tenant_id} data={data} />
        ) : (
          <Reports
            key={data.tenant_id}
            data={data}
            user={user}
            onDenied={clearReport}
            onVerified={acceptReport}
            minutes={snapshot.minutes ?? 0}
            setMinutes={(minutes) =>
              setSnapshot((current) =>
                current === snapshot ? { ...current, minutes } : current,
              )
            }
          />
        ))}
    </main>
  );
}
