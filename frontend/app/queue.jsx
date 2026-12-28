import { stages } from "./queue.mjs";
import "./queue.css";

export function QueueBreakdown({ report, focus, choose, busy }) {
  const n = report.total;
  return (
    <section
      className="queueBreakdown"
      aria-label="Visible applications by current stage"
    >
      <div className="kicker">
        Current stage · All pages ·{" "}
        {new Date(report.as_of).toLocaleString(undefined, {
          dateStyle: "medium",
          timeStyle: "short",
        })}
      </div>
      <div className="tools">
        <h3>
          {n.toLocaleString()} visible{" "}
          {n === 1 ? "application" : "applications"}
        </h3>
        <button
          className="secondary"
          aria-pressed={focus === "all"}
          disabled={busy}
          onClick={() => choose("all")}
        >
          All stages
        </button>
        <button
          className="secondary"
          aria-pressed={focus === "aged"}
          disabled={busy || (!report.aged && focus !== "aged")}
          onClick={() => choose("aged")}
        >
          Applied 7+ days ago · {report.aged.toLocaleString()}
        </button>
      </div>
      <div className="queueBars">
        {stages.map((stage) => {
          const value = report.counts[stage] ?? 0;
          const share = n ? (100 * value) / n : 0;
          return (
            <button
              key={stage}
              type="button"
              aria-pressed={focus === stage}
              onClick={() => choose(stage)}
              disabled={busy || (!value && focus !== stage)}
            >
              <span>{stage}</span>
              <span className="queueTrack" aria-hidden="true">
                <i style={{ width: share + "%" }} />
              </span>
              <strong>{value.toLocaleString()}</strong>
            </button>
          );
        })}
      </div>
      <p>
        Each application counts once. The seven-day filter includes only records
        still at Applied, measured from submission.
      </p>
      <div className="kicker" role="status">
        {report.selected.toLocaleString()} matching ·{" "}
        {focus === "aged"
          ? "Applied 7+ days ago"
          : focus === "all"
            ? "All stages"
            : focus}
      </div>
    </section>
  );
}
