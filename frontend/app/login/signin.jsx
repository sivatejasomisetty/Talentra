"use client";
import { useEffect, useReducer, useState } from "react";
import { roles, emailFor, groups, walkthroughs } from "./roles";
import { Wordmark } from "../report-header";
import PlacementDemo from "./placement-demo.jsx";
import GigDemo from "./gig-demo.jsx";
import BillingDemo, { WorkspaceDemo } from "./billing-demo.jsx";
import { changeSchedule, initialSchedule } from "./gig-demo.mjs";
import HiringDemo from "./hiring-demo.jsx";
import { changeHiring, initialHiring, samplePostings } from "./hiring-demo.mjs";
import JobCapacity from "../job-capacity.jsx";
import "./signin.css";

export default function Login({ demo = false, start, ready, message }) {
  const [role, choose] = useState("recruiter"),
    [active, open] = useState(false);
  const [touch, feedback] = useState(false);
  const [jobs, review] = useReducer(changeHiring, initialHiring);
  const [sharing, change] = useState(false);
  const [allocated, allocate] = useState(0);
  const [schedule, dispatch] = useReducer(changeSchedule, initialSchedule);
  const [locked, lock] = useState(null),
    [error, say] = useState(""),
    [busy, wait] = useState(false);
  const [, name, description, title, ...items] = roles.find(
    ([k]) => k === role,
  );
  useEffect(() => {
    function selectRoleFromLink() {
      const invitation = location.hash.startsWith("#join?");
      const report = !demo && /^#[a-z]+\?workspace=/.test(location.hash);
      if (invitation || report) {
        const params = new URLSearchParams(location.hash.split("?")[1]);
        const role = params.get("role");
        if (
          roles.some(([key]) => key === role) &&
          (invitation ||
            ["recruiter", "employer_admin", "tenant_admin"].includes(role)) &&
          !(role === "platform_admin" && params.has("workspace"))
        )
          choose(role);
      }
    }
    selectRoleFromLink();
    if (!demo) {
      window.addEventListener("hashchange", selectRoleFromLink);
      return () => window.removeEventListener("hashchange", selectRoleFromLink);
    }
  }, [demo]);
  useEffect(() => {
    if (!demo) return;
    fetch("/login/test-session", { cache: "no-store" })
      .then((r) => r.json())
      .then((c) => lock(c.enabled === true))
      .catch(() => say("Could not load test access. Reload to retry."));
  }, [demo]);
  useEffect(() => {
    feedback(
      typeof navigator.vibrate === "function" &&
        !matchMedia("(prefers-reduced-motion: reduce)").matches,
    );
  }, []);
  function switchTo(key) {
    if (touch && !matchMedia("(prefers-reduced-motion: reduce)").matches)
      navigator.vibrate?.(8);
    choose(key);
    say("");
    open(false);
  }
  async function submit(e) {
    e.preventDefault();
    if (busy) return;
    say("");
    wait(true);
    try {
      if (!demo) {
        await start(role);
        return;
      }
      if (locked === null) return;
      if (locked) {
        const form = e.currentTarget;
        const body = JSON.stringify(Object.fromEntries(new FormData(form)));
        form.reset();
        const r = await fetch("/login/test-session", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body,
        });
        if (!r.ok || (await r.json()).view !== role) throw Error();
      }
      open(true);
    } catch {
      say(
        demo
          ? "Test sign-in failed. Check the local demo password."
          : "Sign-in unavailable. Try again.",
      );
    } finally {
      wait(false);
    }
  }
  return (
    <main className="shell entrance">
      <header className="topbar">
        <Wordmark />
        <span className={"report-badge" + (demo ? " demo" : "")}>
          {demo ? "Synthetic demo" : "Workspace sign-in"}
        </span>
        {active ? (
          <button
            className="secondary"
            onClick={() => {
              change(false);
              allocate(0);
              review({ type: "reset" });
              dispatch({ action: "reset" });
              switchTo(role);
            }}
          >
            Sign out
          </button>
        ) : (
          <a href="/#industries">Market trends ↗</a>
        )}
      </header>
      {active && demo && ["placement_officer", "student"].includes(role) ? (
        <PlacementDemo
          student={role === "student"}
          sharing={sharing}
          change={change}
          switchTo={switchTo}
        />
      ) : active ? (
        <section className="desk">
          <div className="kicker">Sample activity</div>
          <h1>
            {name} <em>workspace.</em>
          </h1>
          {demo && role === "employer_admin" && (
            <>
              <JobCapacity jobs={samplePostings(jobs)} sample />
              <button
                className="secondary"
                onClick={() => switchTo("recruiter")}
              >
                Review as recruiter →
              </button>
            </>
          )}
          {demo && ["gig_worker", "employer_admin"].includes(role) && (
            <GigDemo
              worker={role === "gig_worker"}
              schedule={schedule}
              dispatch={dispatch}
              switchTo={switchTo}
            />
          )}
          {demo && ["candidate", "recruiter"].includes(role) && (
            <HiringDemo
              candidate={role === "candidate"}
              jobs={jobs}
              dispatch={review}
              switchTo={switchTo}
            />
          )}
          {demo && role === "billing_admin" && (
            <BillingDemo allocated={allocated} />
          )}
          {demo && role === "tenant_admin" && (
            <WorkspaceDemo
              allocated={allocated}
              allocate={allocate}
              switchTo={switchTo}
            />
          )}
          {![
            "gig_worker",
            "recruiter",
            "employer_admin",
            "billing_admin",
            "tenant_admin",
          ].includes(role) && (
            <div className="deskBody">
              <div>
                <h2>{title}</h2>
                <p>{description}</p>
              </div>
              <div>
                {items.map(([label, value]) => (
                  <div key={label}>
                    <span>{label}</span>
                    <strong>{value}</strong>
                  </div>
                ))}
                {role === "platform_admin" && (
                  <a href="/benchmark">Open benchmark checks →</a>
                )}
              </div>
            </div>
          )}
          <button className="secondary" onClick={() => switchTo(role)}>
            Switch role
          </button>
        </section>
      ) : (
        <div className="entryGrid">
          <section>
            <div className="kicker">01 / Choose your role</div>
            <h1>
              {demo ? (
                <>
                  Explore <em>Talentra.</em>
                </>
              ) : (
                <>
                  Welcome <em>back.</em>
                </>
              )}
            </h1>
            <div
              className="roleList"
              role="group"
              aria-label="Choose your role"
            >
              {groups.map(([group, keys]) => (
                <fieldset key={group}>
                  <legend>{group}</legend>
                  <div>
                    {keys.map((key) => {
                      const [, label] = roles.find(([id]) => id === key);
                      return (
                        <button
                          type="button"
                          key={key}
                          disabled={busy}
                          aria-pressed={role === key}
                          onClick={() => switchTo(key)}
                        >
                          {label}
                          <span aria-hidden="true">
                            {role === key ? "●" : "↗"}
                          </span>
                        </button>
                      );
                    })}
                  </div>
                </fieldset>
              ))}
            </div>
          </section>
          <form
            method="post"
            key={role}
            onSubmit={submit}
            className="entryForm"
            aria-busy={busy}
          >
            <div className="kicker">
              02 / {demo ? (locked ? "Test access" : "Preview") : "Sign in"}
            </div>
            <h2 aria-live="polite">{name}</h2>
            <p>{description}</p>
            {demo && (
              <div className="rolePreview">
                <strong>
                  {walkthroughs[role] ? "Interactive demo" : "Sample report"}
                </strong>
                <p>{walkthroughs[role] || title}</p>
              </div>
            )}
            {demo && locked && (
              <label>
                Test email
                <input
                  type="email"
                  name="email"
                  autoComplete="off"
                  readOnly
                  value={emailFor(role)}
                />
              </label>
            )}
            {demo && locked && (
              <label>
                Local test password
                <input
                  name="password"
                  type="password"
                  autoComplete="off"
                  maxLength={128}
                  required
                />
              </label>
            )}
            <button
              className="enter"
              disabled={busy || (demo ? locked === null : !ready)}
            >
              {busy
                ? "Please wait…"
                : demo
                  ? locked
                    ? "Test sign in →"
                    : "Open sample workspace →"
                  : "Continue with identity provider →"}
            </button>
            <p role="status">{error || message}</p>
            <p className="caption">
              {demo
                ? locked
                  ? "Sample data only. Never enter a real password."
                  : "Sample data only. No account needed. Sign out or reload to reset."
                : "Your organisation verifies your identity and access. Choosing a role only changes the starting view."}
            </p>
          </form>
        </div>
      )}
    </main>
  );
}
