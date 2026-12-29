"use client";
import { useEffect, useState } from "react";
import dynamic from "next/dynamic";
import { Wordmark } from "./report-header";
import { Share } from "./visuals";
import { roles, groups } from "./login/roles";
import market from "./market.json";
import periods from "./industry-periods.json";
import Cities from "./cities.jsx";
import IndustryTrends from "./industry-trends.jsx";
import "./home.css";

const Workspace = dynamic(() => import("./dashboard"), {
  loading: () => (
    <main className="shell">
      <p role="status">Opening your workspace…</p>
    </main>
  ),
});
const source =
  "https://www.infoedge.in/pdfs/News_Events_pdfs/Naukri-Jobspeak-November-2026.pdf";
const citation = source + "#page=8";
const sectors = Object.keys(market);
const months = [
  "Nov 2025",
  "Dec 2025",
  "Jan 2026",
  "Feb 2026",
  "Mar 2026",
  "Apr 2026",
  "May 2026",
  "Jun 2026",
  "Jul 2026",
  "Aug 2026",
  "Sep 2026",
  "Oct 2026",
  "Nov 2026",
];
const n = (value) => value.toLocaleString("en-US");
const points = (key, combined) =>
  combined ? periods[key] : { prior: market[key][0], current: market[key][12] };
function delta(key, combined) {
  const { prior, current } = points(key, combined);
  return (100 * (current - prior)) / prior;
}
const change = (key, combined) =>
  delta(key, combined).toLocaleString("en-US", {
    signDisplay: "exceptZero",
    maximumFractionDigits: 1,
  }) + "%";
function Pulse({ sector, choose, month, pick }) {
  const series = market[sector];
  const limit = Math.ceil(Math.max(...series) / 100) * 100;
  return (
    <section
      id="market"
      className="marketPulse"
      aria-label="India hiring activity"
    >
      <div className="pulseTop">
        <span>India · Hiring activity</span>
        <select
          aria-label="Industry"
          value={sector}
          onChange={(e) => choose(e.target.value)}
        >
          {sectors.map((key) => (
            <option key={key}>{key}</option>
          ))}
        </select>
      </div>
      <div className="marketReadout" aria-live="polite">
        <strong>{n(series[month])}</strong>
        <span>
          {months[month]}
          <br />
          Index points
        </span>
      </div>
      <div className="marketScroll">
        <div className="marketBars" role="group" aria-label="Monthly index">
          {series.map((value, i) => (
            <button
              key={i}
              aria-pressed={i === month}
              aria-label={months[i] + ", " + n(value) + " index points"}
              onClick={() => pick(i)}
              onFocus={(event) => {
                const button = event.currentTarget;
                if (button.matches(":focus-visible")) {
                  button.scrollIntoView({
                    block: "nearest",
                    inline: "nearest",
                  });
                }
                pick(i);
              }}
              onPointerMove={(e) => {
                if (e.pointerType === "mouse" && (e.movementX || e.movementY))
                  pick(i);
              }}
            >
              <span style={{ height: (100 * value) / limit + "%" }} />
            </button>
          ))}
        </div>
        <div className="marketAxis">
          <span>Nov ’25</span>
          <span>May ’26</span>
          <span>Nov ’26</span>
        </div>
      </div>
      <div className="marketFoot">
        <a href={citation} target="_blank" rel="noreferrer">
          Naukri JobSpeak ↗
        </a>
        <span>
          Nov ’26 vs Nov ’25 <b>{change(sector)}</b>
        </span>
      </div>
    </section>
  );
}

function Directory() {
  return (
    <nav aria-label="Workspaces" id="workspaces" className="homeDirectory">
      {groups.map(([label, keys]) => (
        <div key={label}>
          <h3>{label}</h3>
          {keys.map((key) => {
            const [, name, desc] = roles.find(([id]) => id === key);
            return (
              <a key={key} href={"/login#join?role=" + key}>
                <strong>
                  {name} <span aria-hidden="true">↗</span>
                </strong>
                <span>{desc}</span>
              </a>
            );
          })}
        </div>
      ))}
    </nav>
  );
}

function Industries({ sector, choose, combined, setCombined }) {
  const params = new URLSearchParams({
    industry: sector,
    period: combined ? "oct-nov" : "nov",
  });
  const ranking = [...sectors].sort(
    (a, b) => delta(b, combined) - delta(a, combined),
  );
  const scale = Math.max(
    ...sectors.flatMap((k) => [Math.abs(delta(k)), Math.abs(delta(k, true))]),
  );
  const increases = ranking.filter((k) => delta(k, combined) > 0).length;
  const reversal = delta(sector, true) * delta(sector, false) < 0;
  return (
    <section
      id="industries"
      className="industrySection"
      aria-label="Industry comparison"
    >
      <div>
        <div className="kicker">India / 2026 vs 2025</div>
        <h2>
          Hiring by <em>industry.</em>
        </h2>
        <div className="industryDetail" aria-live="polite" id="industry-detail">
          <strong>{sector}</strong>
          <span className="kicker">Index points</span>
          {[false, true].map((pair) => {
            const { prior, current } = points(sector, pair);
            return (
              <div
                key={String(pair)}
                className={combined === pair ? "chosenWindow" : ""}
              >
                <span>{pair ? "Oct–Nov" : "Nov"}</span>
                <span>
                  {n(prior)} → {n(current)}
                </span>
                <b>{change(sector, pair)}</b>
              </div>
            );
          })}
          {reversal && <p>The direction changes when October is included.</p>}
        </div>
        <div className="industryActions">
          <Share path={"/?" + params + "#industries"} />
          <a className="cityJump" href="#trends">
            Compare all 52 industries ↓
          </a>
        </div>
        <details>
          <summary>How to read the index</summary>
          <p>
            Naukri combines job postings and recruiter searches. July 2008 is
            the base of 1,000. These points measure activity. They cannot tell
            us how many people applied or were hired.
          </p>
          <p>
            Each row compares the same period one year apart. November uses
            monthly values. Oct–Nov uses the two index levels printed for that
            period. We calculate changes to one decimal place. The bars use the
            same scale in both views.
          </p>
          <p>
            JobSpeak excludes gig work, hyperlocal hiring and campus placements.
            The addition of free listings can temporarily lift activity.
          </p>
          <a href={citation} target="_blank" rel="noreferrer">
            Read the source table · page 8 ↗
          </a>
        </details>
      </div>
      <div className="industryRows">
        <div className="industryControl">
          <div role="group" aria-label="Industry period">
            <button
              type="button"
              aria-pressed={!combined}
              onClick={() => setCombined(false)}
            >
              November
            </button>
            <button
              type="button"
              aria-pressed={combined}
              onClick={() => setCombined(true)}
            >
              Oct–Nov
            </button>
          </div>
          <span aria-live="polite">
            {increases} of {ranking.length} rose
          </span>
        </div>
        <div className="industryHead">
          <span>Industry</span>
          <span>{combined ? "Oct–Nov" : "Nov"} ’25 → ’26</span>
          <span>Change</span>
        </div>
        {ranking.map((k) => (
          <button
            key={k}
            aria-pressed={sector === k}
            onClick={() => {
              choose(k);
              if (combined) {
                const detail = document.getElementById("industry-detail");
                if (detail.getBoundingClientRect().top < 0)
                  detail.scrollIntoView({ block: "nearest" });
                return;
              }
              document
                .getElementById("market")
                .querySelector("select")
                .focus({ preventScroll: true });
              document
                .getElementById("market")
                .scrollIntoView({ block: "center" });
            }}
          >
            <span>{k}</span>
            <span className="industryTrack" aria-hidden="true">
              <i
                style={{
                  width: (Math.abs(delta(k, combined)) * 50) / scale + "%",
                  [delta(k, combined) < 0 ? "right" : "left"]: "50%",
                  background: delta(k, combined) < 0 ? "#d95022" : "#5146cf",
                }}
              />
            </span>
            <b>{change(k, combined)}</b>
          </button>
        ))}
        <p className="industryHint">
          {combined
            ? "Select a row to compare both periods."
            : "Select a row to explore the monthly trend above."}
        </p>
      </div>
    </section>
  );
}

export default function Home({ connected }) {
  const [workspace, open] = useState(false);
  const [sector, setSector] = useState("Software");
  const [combined, setCombined] = useState(false);
  const [month, pick] = useState(12);
  function choose(key) {
    setSector(key);
    pick(12);
  }
  useEffect(() => {
    // Older report links target /#report?workspace=... . A fragment change
    // alone would retain the already mounted workspace in this tab.
    if (!connected) return;
    function openSharedReport() {
      if (/^#[a-z]+\?workspace=/.test(location.hash))
        location.replace("/login" + location.hash);
    }
    window.addEventListener("hashchange", openSharedReport);
    return () => window.removeEventListener("hashchange", openSharedReport);
  }, [connected]);
  useEffect(() => {
    // Existing provider return URLs and shared report links both use the root.
    // Stay mounted when the provider callback clears its fragment.
    if (
      connected &&
      (/[&#](code|error)=/.test(location.hash) ||
        /^#[a-z]+\?workspace=/.test(location.hash))
    ) {
      open(true);
    } else if (
      !connected &&
      ["days", "source", "status", "month"].some((k) =>
        new URLSearchParams(location.search).has(k),
      )
    ) {
      const legacy = new URLSearchParams(location.search);
      const params = new URLSearchParams();
      for (const key of ["days", "source", "status", "month"])
        if (legacy.has(key)) params.set(key, legacy.get(key));
      location.replace("/simulation?" + params);
    } else {
      const shared = new URLSearchParams(location.search);
      const industry = shared.get("industry");
      const period = shared.get("period");
      if (sectors.includes(industry) && ["oct-nov", "nov"].includes(period)) {
        setSector(industry);
        setCombined(period === "oct-nov");
      }
    }
  }, [connected]);
  if (workspace) return <Workspace />;
  return (
    <main className="shell home">
      <header className="topbar">
        <Wordmark />
        <nav aria-label="Main">
          <a href="#workspaces">Workspaces</a>
          <a href="#industries">Market trends</a>
          <a href="#tour">Product tour</a>
        </nav>
        <a className="homeSign" href="/login">
          {connected ? "Sign in" : "Try a workspace"} ↗
        </a>
      </header>
      <div className="homeHero">
        <section>
          <div className="kicker">
            <i /> Talentra / Hiring &amp; careers
          </div>
          <h1>
            Find work.
            <br />
            <em>Find talent.</em>
          </h1>
          <p>
            Track applications, hire for your team or manage campus placements.
          </p>
          <div className="homeActions">
            <a className="primaryHome" href="/login">
              {connected ? "Sign in to Talentra" : "Explore demo roles"}{" "}
              <span>→</span>
            </a>
            <a href="#workspaces">Choose your role</a>
          </div>
          <small>
            {connected
              ? "Your organisation verifies your access."
              : "Public demo · Sample workspaces only"}
          </small>
        </section>
        <Pulse sector={sector} choose={choose} month={month} pick={pick} />
      </div>
      <div className="directoryTitle">
        <h2>
          Your <em>workspace.</em>
        </h2>
        <p>
          {connected
            ? "Choose a starting view. Your account determines what you can access."
            : "Choose a role to explore a sample workspace."}
        </p>
      </div>
      <Directory />
      <Industries
        sector={sector}
        choose={choose}
        combined={combined}
        setCombined={setCombined}
      />
      <IndustryTrends source={source} months={months} />
      <Cities source={source} />
      <aside className="careerSignal">
        <div>
          <div className="kicker">LinkedIn / India</div>
          <strong>+55%</strong>
        </div>
        <div>
          <h3>Entry-level hiring for AI engineers</h3>
          <p>
            LinkedIn reported this year-over-year increase for India in its
            October 2026 research. This tracks hiring in one occupation,
            separate from Naukri’s industry index.
          </p>
        </div>
        <a
          href="https://news.linkedin.com/2026/linkedin-data-shows-where-opportunity-is-emerging-as-work-changes"
          target="_blank"
          rel="noreferrer"
        >
          Read the research ↗
        </a>
      </aside>
      <footer id="tour">
        <h2>
          Product <em>tour.</em>
        </h2>
        <div>
          <h3>{connected ? "Workspace" : "Try a workspace"}</h3>
          <a href="/login">{connected ? "Sign in" : "Explore sample roles"}</a>
          {connected && <a href="/insights">Workspace analytics</a>}
        </div>
        <div>
          <h3>Sample data</h3>
          <a href="/simulation">Hiring overview · synthetic</a>
          <a href="/studio?view=simulation">Job categories · synthetic</a>
          {!connected && <a href="/insights">KPI explorer · synthetic</a>}
          {!connected && (
            <a href="/insights?metric=11">Open job age · synthetic</a>
          )}
        </div>
        <div>
          <h3>Engineering</h3>
          <a href="/studio">Job families by source</a>
          <a href="/benchmark">Synthetic benchmark</a>
          <a href="/evidence">Evidence &amp; scorecard</a>
          <a href="/evidence#release-review">Release review</a>
          <a href="/studio?view=schema">Schema explorer</a>
        </div>
      </footer>
    </main>
  );
}
