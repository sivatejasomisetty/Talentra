"use client";
import { useState } from "react";
import { batchPlan } from "./handoff.mjs";
import "./handoff.css";

const fmt = (v) => v.toLocaleString("en-US");
const steps = ["Verify archive", "Restore copy", "Continue load"];

function LoadPlan({ done }) {
  const [size, setSize] = useState(50000);
  const [batch, setBatch] = useState(1);
  const { first, last, count, remaining, after } = batchPlan(done, size, batch);
  return (
    <>
      <div className="handoffHead">
        <label>
          Applications per batch
          <select
            value={size}
            onChange={(e) => {
              setSize(Number(e.target.value));
              setBatch(1);
            }}
          >
            {[25000, 50000, 100000].map((v) => (
              <option key={v} value={v}>
                {fmt(v)}
              </option>
            ))}
          </select>
        </label>
        <span>{fmt(remaining)} remaining</span>
      </div>
      <div className="batchPath" aria-hidden="true">
        {Array.from({ length: count }, (_, i) => (
          <i
            key={i}
            className={i === batch - 1 ? "current" : i < batch ? "before" : ""}
          />
        ))}
      </div>
      <input
        type="range"
        aria-label="Planned batch"
        min="1"
        max={count}
        value={batch}
        onChange={(e) => setBatch(Number(e.target.value))}
      />
      <div aria-live="polite">
        <span className="kicker">
          Batch {batch} of {count}
        </span>
        <strong>
          {fmt(first)} – {fmt(last)}
        </strong>
        <p>{fmt(after)} applications would remain after this batch.</p>
      </div>
      <p className="caption">
        Planning only. Resume at {fmt(done + 1)} after the restored database
        passes its checks. Use one loader and confirm the final visibility
        grants after ingestion.
      </p>
    </>
  );
}

export default function Handoff({ data }) {
  const [active, setActive] = useState(0);
  if (!data) return null;
  return (
    <section id="handoff" className="transfer" aria-label="Database handoff">
      <div className="handoffHead">
        <h2>
          Database <em>handoff.</em>
        </h2>
        <span className="kicker">Synthetic archive · {data.version}</span>
      </div>
      <div className="transferLayout">
        <div className="transferSteps" role="group" aria-label="Handoff step">
          {steps.map((name, i) => (
            <button
              type="button"
              key={name}
              aria-pressed={active === i}
              onClick={() => setActive(i)}
            >
              <span>0{i + 1}</span> {name}{" "}
              <small>
                {
                  [
                    "Offline checks passed",
                    "Pending",
                    data.applications < 5000000
                      ? "Plan batches"
                      : "Target reached",
                  ][i]
                }
              </small>
            </button>
          ))}
        </div>
        <div className="transferPanel">
          {active === 0 && (
            <>
              <div className="kicker">Consecutive application IDs</div>
              <strong>1 – {fmt(data.applications)}</strong>
              <p>
                Every application in this range matched its expected candidate,
                job and tenant. All {fmt(data.checkedCells)} daily source and
                status totals matched the saved report.
              </p>
              <div className="proofLine">
                Compressed archive{" "}
                <b>{(data.bytes / 2 ** 20).toFixed(1)} MiB</b>
              </div>
              <div className="proofLine">
                Tables with row security{" "}
                <b>
                  {data.rls} of {data.tables}
                </b>
              </div>
              <div className="proofLine">
                Final placement grants <b>{fmt(data.grants)} of 1,000</b>
              </div>
            </>
          )}
          {active === 1 && (
            <>
              <div className="kicker">Archive / current schema</div>
              <strong>
                {data.version} / {data.checkout}
              </strong>
              <p>
                Use the archive for a separate benchmark copy. The signed-in
                website expects the current schema.
              </p>
              <ol>
                <li>
                  Transfer the dump and manifest privately. Verify the digest
                  through a separate channel.
                </li>
                <li>
                  Restore to a fresh, approved local database. Record the
                  restore and validation times.
                </li>
                <li>
                  Reconcile counts, permissions and role denials before handing
                  over access.
                </li>
              </ol>
              <p className="caption">
                Recovery time and restored permissions are still unverified.
              </p>
            </>
          )}
          {active === 2 &&
            (data.applications < 5000000 ? (
              <LoadPlan done={data.applications} />
            ) : (
              <p>
                Application target reached. Verify grants and runtime
                permissions before sign-off.
              </p>
            ))}
        </div>
      </div>
    </section>
  );
}
