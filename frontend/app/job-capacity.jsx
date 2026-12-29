"use client";
import { useState } from "react";
import { jobCapacity } from "./job-capacity.mjs";
import "./job-capacity.css";

const number = (n) => n.toLocaleString("en-US");
export default function JobCapacity({ jobs, sample = false }) {
  const [search, setSearch] = useState("");
  const [rank, setRank] = useState("applications");
  const [short, setShort] = useState(false);
  const query = search.trim().toLowerCase();
  const visible = jobs.filter(
    (j) =>
      [j.title, j.city, j.reference].join(" ").toLowerCase().includes(query) &&
      (!short || j.joined < j.positions),
  );
  const { rows, positions, covered, gap, excess, applications } =
    jobCapacity(visible);
  rows.sort(
    (a, b) => b[rank] - a[rank] || a.reference.localeCompare(b.reference),
  );
  return (
    <section className="jobCapacity" aria-label="Posting capacity">
      <div className="tools">
        <h2>
          Hiring <em>capacity.</em>
        </h2>
        <input
          type="search"
          aria-label="Search jobs"
          placeholder="Job, city or reference"
          value={search}
          onChange={(event) => setSearch(event.target.value)}
        />
        <select
          aria-label="Rank postings"
          value={rank}
          onChange={(event) => setRank(event.target.value)}
        >
          <option value="applications">Most applications</option>
          <option value="joined">Most joined</option>
          <option value="gap">Largest gap</option>
          <option value="excess">Most over capacity</option>
        </select>
        <button
          className="secondary"
          aria-pressed={short}
          onClick={() => setShort(!short)}
        >
          Gaps only
        </button>
      </div>
      <p className="capacityNote">
        {sample
          ? "Sample postings shared with the recruiter view."
          : "Up to ten visible postings with the most applications, including closed jobs."}{" "}
        Filters apply to this list.
      </p>
      <div aria-live="polite">
        {!rows.length ? (
          <p>{jobs.length ? "No matching jobs." : "No visible postings."}</p>
        ) : (
          <>
            <div className="capacityTotals">
              <div>
                <span className="kicker">Applications</span>
                <strong>{number(applications)}</strong>
              </div>
              <div>
                <span className="kicker">Positions covered</span>
                <strong>
                  {number(covered)} of {number(positions)}
                </strong>
              </div>
              <div>
                <span className="kicker">Gap</span>
                <strong>{number(gap)}</strong>
              </div>
            </div>
            {excess > 0 && (
              <p className="capacityWarning">
                Review {number(excess)} {excess === 1 ? "join" : "joins"} above
                capacity. Excess joins cannot cover another job’s gap.
              </p>
            )}
          </>
        )}
      </div>
      {rows.map((job) => (
        <article key={job.reference} className="capacityJob">
          <div>
            <strong>{job.title}</strong>
            <small>
              {[job.reference, job.city, job.status]
                .filter(Boolean)
                .join(" · ")}
            </small>
          </div>
          <div className="capacityMeasure">
            <span>{number(job.applications)} applications</span>
            <span>
              {number(job.joined)} joined · {number(job.positions)} positions
            </span>
            <div aria-hidden="true">
              <i
                style={{
                  width:
                    Math.min(100, (100 * job.joined) / job.positions) + "%",
                }}
              />
            </div>
          </div>
          <strong className={job.excess ? "capacityWarning" : ""}>
            {job.excess
              ? number(job.excess) + " over capacity"
              : job.gap
                ? "Gap of " + number(job.gap)
                : "At capacity"}
          </strong>
        </article>
      ))}
      <p className="capacityNote">
        Each bar compares visible applications currently marked joined with
        recorded positions. A gap can remain on a closed posting. Historical
        fill rate requires the original opening records.
      </p>
    </section>
  );
}
