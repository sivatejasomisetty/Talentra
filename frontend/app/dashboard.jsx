"use client";
import Hiring from "./hiring";
import Publishing from "./publishing";
import Login from "./login/signin";
import { hiring } from "./login/roles";
import Categories from "./studio/categories";
import { Mix, Share } from "./visuals";
import { useState, useEffect } from "react";
import { previewData, validateOverview } from "./data";
const fmt = (n) => n.toLocaleString("en-US", { maximumFractionDigits: 2 });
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
  const [pick, set] = useState(-1);
  const rows = data.applications_by_status,
    row = rows[pick],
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
          <button className="secondary" onClick={() => set(row ? -1 : 0)}>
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
                  opacity={!row || pick === i ? 1 : 0.25}
                  onClick={() => set(i)}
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
              aria-pressed={pick === i}
              onClick={() => set(i)}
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
  const volume = total("value"),
    joins = total("joined");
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
      <Mix
        label="Application share by source"
        rows={rows.map((r) => [r.label, r.value])}
        selected={selected}
        onSelect={channel}
      />
      <div className="source-grid">
        <div>
          <div className="kicker">Still applied · over 7 days old</div>
          <strong id="aging">
            {fmt(
              selected
                ? (rows.find((r) => r.label === selected)?.aged_applied ?? 0)
                : total("aged_applied"),
            )}
          </strong>
          <p>
            {selected || "All sources"} · Current status by submission date.
            Recent applicants have had less time to join.
          </p>
        </div>
        <div>
          {!rows.length && "No submissions in this period."}
          {rows
            .filter((r) => !selected || selected === r.label)
            .map((r) => (
              <div className="comparison-row" key={r.label}>
                <b>
                  {r.label}
                  <small>{fmt(r.aged_applied)} aged</small>
                </b>
                <div>
                  <small>
                    {fmt(r.value)} applications · {fmt(r.joined)} joined
                  </small>
                  <i style={{ width: (r.value * 100) / volume + "%" }} />
                  <i style={{ width: (r.joined * 100) / (joins || 1) + "%" }} />
                </div>
                <output>
                  {fmt((r.value * 100) / volume)}%<br />
                  {joins ? fmt((r.joined * 100) / joins) + "%" : "—"}
                </output>
              </div>
            ))}
          <div className="key">
            <span>Share of applications</span>
            <span>Share of joined</span>
          </div>
        </div>
      </div>
    </section>
  );
}

function Details({ data, view }) {
  const [query, search] = useState(""),
    [rank, sort] = useState("applications"),
    [months, period] = useState(12);
  const jobs = data.top_jobs_by_applications
    .filter((j) =>
      (j.title + " " + j.city).toLowerCase().includes(query.toLowerCase()),
    )
    .sort((a, b) => b[rank] - a[rank]);
  const m = data.metrics;
  const metrics = [
    ["Active affiliations", m.registered_candidates],
    ["Published jobs", m.published_jobs],
    ["Applications", m.applications],
    ["Unique applicants", m.unique_applicants],
    ["Applications per job", m.total_jobs ? m.applications_per_job : null],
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
        <h2>Workspace totals</h2>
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
        <div className="grid charts">
          {series.map(([title, values], i) => {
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
      <section hidden={view !== "jobs"}>
        <div id="jobs" className="tools">
          <h2>Top jobs</h2>
          <input
            aria-label="Search jobs"
            placeholder="Job or city"
            onChange={(e) => search(e.target.value)}
          />
          <select aria-label="Sort jobs" onChange={(e) => sort(e.target.value)}>
            <option value="applications">Most applications</option>
            <option value="joined">Most joined</option>
          </select>
        </div>
        <div className="table-wrap">
          <table className="data-table">
            <thead>
              <tr>
                {["Job", "City", "Status", "Applications", "Joined"].map(
                  (x) => (
                    <th key={x}>{x}</th>
                  ),
                )}
              </tr>
            </thead>
            <tbody>
              {jobs.map((j, i) => (
                <tr key={i}>
                  <td>{j.title}</td>
                  <td>{j.city}</td>
                  <td>{j.status}</td>
                  <td>{fmt(j.applications)}</td>
                  <td>{fmt(j.joined)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        {!jobs.length && "No matching jobs."}
      </section>
    </>
  );
}
const pages = {
  overview: [
    "Hiring",
    "pulse.",
    "Select a status to see its share of applications.",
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
function Reports({ data }) {
  const [view, setView] = useState("overview");
  useEffect(() => {
    const change = () => {
      const key = location.hash.slice(1);
      setView(Object.hasOwn(pages, key) ? key : "overview");
    };
    change();
    window.addEventListener("hashchange", change);
    return () => window.removeEventListener("hashchange", change);
  }, []);
  const [heading, accent, subtitle] = pages[view];
  return (
    <>
      <nav className="sections" aria-label="Hiring reports">
        {Object.keys(pages).map((key, i) => (
          <a
            key={key}
            href={"#" + key}
            aria-current={view === key ? "page" : undefined}
          >
            {["Overview", "Sources", "Activity", "Demand", "Top jobs"][i]}
          </a>
        ))}
      </nav>
      <div className="titleline">
        <h1>
          {heading} <em>{accent}</em>
        </h1>
      </div>
      <div className="tools">
        <p className="intro">{subtitle}</p>
        <Share
          path={
            "/#" + view + "?workspace=" + encodeURIComponent(data.tenant_id)
          }
        />
      </div>
      {view === "overview" && <Skyline data={data} />}
      <div hidden={view !== "sources"}>
        <Sources data={data} />
      </div>
      {view === "demand" && (
        <Categories key={data.snapshot_at} rows={data.category_months} />
      )}
      <Details data={data} view={view} />
    </>
  );
}
function Personal({ user, intent }) {
  const [counts, setCounts] = useState(null);
  useEffect(() => {
    const controller = new AbortController();
    fetch("/api/v1/me", {
      headers: { Authorization: "Bearer " + user.access_token },
      cache: "no-store",
      redirect: "error",
      signal: controller.signal,
    })
      .then((r) => {
        if (!r.ok) throw Error();
        return r.json();
      })
      .then(setCounts)
      .catch(() => {
        if (!controller.signal.aborted) setCounts(false);
      });
    return () => controller.abort();
  }, [user]);
  if (!counts)
    return (
      <p role="status">
        {counts === false
          ? "Personal activity unavailable."
          : "Loading your activity…"}
      </p>
    );
  return (
    <section>
      <div className="titleline">
        <h1>
          {intent === "gig_worker"
            ? "Gig"
            : intent === "student"
              ? "Student"
              : "Candidate"}{" "}
          <em>activity.</em>
        </h1>
      </div>
      <div className="tools">
        {intent !== "gig_worker" &&
          Number.isSafeInteger(counts.applications) && (
            <span>My applications · {fmt(counts.applications)}</span>
          )}
        {intent === "gig_worker" &&
          Number.isSafeInteger(counts.gig_assignments) && (
            <span>My gig assignments · {fmt(counts.gig_assignments)}</span>
          )}
        {(intent === "gig_worker"
          ? counts.gig_assignments
          : counts.applications) == null && (
          <span>No matching profile linked to this account.</span>
        )}
      </div>
      <details>
        <summary>About workspace access</summary>
        <p>For a different role, end this session and sign in again.</p>
      </details>
    </section>
  );
}
export default function Dashboard({ authenticatedOnly = false }) {
  const [candidateScope, openScope] = useState("");
  const [intent, setIntent] = useState("");
  const [workspace, chooseWorkspace] = useState("");
  const [data, show] = useState(authenticatedOnly ? null : previewData),
    [message, say] = useState(""),
    [manager, configure] = useState(null),
    [user, signIn] = useState(null),
    [busy, loading] = useState(false);
  useEffect(() => {
    let disposed = false;
    const callback = /[&#](code|error)=/.test(location.hash);
    const url = location.href;
    if (callback) show(null);
    async function start() {
      const response = await fetch("/auth/browser", { cache: "no-store" });
      if (!response.ok) throw Error();
      const config = await response.json();
      if (!config.client_id) {
        if (callback || authenticatedOnly) throw Error();
        return;
      }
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
        if (
          hiring.includes(session.state?.intent) &&
          Object.hasOwn(pages, report) &&
          /^[a-f0-9-]{36}$/i.test(tenant || "")
        ) {
          history.replaceState(null, "", "/#" + report);
          chooseWorkspace(tenant);
          await fetchWorkspace(tenant, session);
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
  async function load(event) {
    event.preventDefault();
    const tenant = new FormData(event.currentTarget)
      .get("workspace")
      .trim()
      .toLowerCase();
    await fetchWorkspace(tenant, user);
  }
  async function fetchWorkspace(tenant, user) {
    show(null);
    loading(true);
    say("Loading workspace…");
    try {
      if (user.expired) throw Error();
      const result = await fetch("/api/v1/analytics/overview", {
        headers: {
          Authorization: "Bearer " + user.access_token,
          "X-Tenant-Id": tenant,
        },
        cache: "no-store",
        redirect: "error",
      });
      if (!result.ok) throw Error();
      const body = await result.json();
      validateOverview(body);
      if (body.tenant_id !== tenant) throw Error();
      show(body);
      say("");
    } catch {
      say("Could not open this workspace. Check membership and sign-in.");
    } finally {
      loading(false);
    }
  }
  if (authenticatedOnly && !user)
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
          <span className="report-badge demo">
            {data === previewData
              ? "Synthetic preview"
              : new Date(data.snapshot_at).toLocaleString()}
          </span>
        )}
        {user && (
          <button className="secondary" onClick={() => location.replace("/")}>
            End local session
          </button>
        )}
      </header>
      {user && intent === "gig_worker" && !data && (
        <Personal user={user} intent={intent} />
      )}
      {user && applicant && (
        <>
          <div className="titleline">
            <h1>
              {intent === "student" ? "Student" : "Candidate"}{" "}
              <em>workspace.</em>
            </h1>
          </div>
          <p className="caption">
            Use the workspace ID from the employer’s invitation. Jobs and
            applications are scoped to that organisation.
          </p>
          <form
            className="tools"
            onSubmit={(e) => {
              e.preventDefault();
              openScope(workspace.toLowerCase());
            }}
          >
            <input
              aria-label="Employer workspace ID"
              placeholder="Employer workspace ID"
              required
              pattern="[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"
              value={workspace}
              onChange={(e) => {
                openScope("");
                chooseWorkspace(e.target.value.trim());
              }}
            />
            <button className="secondary">Open jobs</button>
          </form>
          {candidateScope && (
            <Hiring
              key={candidateScope}
              user={user}
              tenant={candidateScope}
              onChanged={() => {}}
            />
          )}
        </>
      )}
      {user &&
        !applicant &&
        intent !== "gig_worker" &&
        !hiring.includes(intent) &&
        !data && (
          <p role="status">
            Signed in. This role does not have a dedicated live dashboard yet.
          </p>
        )}
      {user && hiring.includes(intent) && !data && (
        <div className="titleline">
          <h1>
            Hiring <em>workspace.</em>
          </h1>
        </div>
      )}
      {user && hiring.includes(intent) && (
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
      <div role="status">{message}</div>
      {user && data && intent === "recruiter" && (
        <Hiring
          key={"queue-" + data.tenant_id}
          recruiter
          user={user}
          tenant={data.tenant_id}
          onChanged={() =>
            say("Application changed. Refresh data for current analytics.")
          }
        />
      )}
      {user && data && ["tenant_admin", "employer_admin"].includes(intent) && (
        <Publishing
          key={"publish-" + data.tenant_id}
          user={user}
          tenant={data.tenant_id}
        />
      )}
      {data && <Reports key={data.tenant_id} data={data} />}
      {data === previewData && (
        <footer className="tools">
          <a href="/benchmark" className="secondary">
            Open benchmark report ↗
          </a>
        </footer>
      )}
    </main>
  );
}
