"use client";
import { CampusReport } from "../campus";
import { placementSample } from "./placement-demo.mjs";

export default function PlacementDemo({ student, sharing, change, switchTo }) {
  const data = placementSample(sharing);
  return (
    <section className="desk">
      {student ? (
        <>
          <div className="kicker">Aarohan Institute · Simulated student</div>
          <h1>
            Student <em>workspace.</em>
          </h1>
          <div className="deskBody">
            <div>
              <h2>
                Placement <em>sharing.</em>
              </h2>
              <p>
                Try sharing a single application. Switch roles to see how
                permission changes the university’s totals. Signing out resets
                the sample.
              </p>
              <button className="secondary" onClick={() => change(!sharing)}>
                {sharing ? "Revoke sample access" : "Share sample application"}
              </button>
            </div>
            <div aria-live="polite">
              <div>
                <span>Graduate engineer</span>
                <strong>Joined</strong>
              </div>
              <div>
                <span>University access</span>
                <strong>{sharing ? "Shared · 30 days" : "Off"}</strong>
              </div>
              <div>
                <span>Employer application</span>
                <strong>Retained</strong>
              </div>
            </div>
          </div>
        </>
      ) : (
        <CampusReport data={data} />
      )}
      <div className="tools">
        <button
          className="secondary"
          onClick={() => switchTo(student ? "placement_officer" : "student")}
        >
          Switch to {student ? "Placement officer" : "Student"} sample →
        </button>
        <button
          className="secondary"
          onClick={() => switchTo(student ? "student" : "placement_officer")}
        >
          Switch role
        </button>
      </div>
    </section>
  );
}
