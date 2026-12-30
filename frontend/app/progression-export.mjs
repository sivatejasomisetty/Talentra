import { utc } from "./export-time.mjs";
import { rates } from "./progression.mjs";

// Only validated counts, times and fixed report labels belong in the file.
// In particular, never copy API properties or workspace identifiers wholesale.
export function progressionCsv(data, tenant, days) {
  const pairs = rates(data, tenant, days);
  const since = utc(data.since),
    cutoff = utc(data.as_of);
  const { submitted, missing, response, postings, speed } = data;
  const recorded = submitted - missing;
  const rows = [
    [
      "From UTC inclusive",
      "Through UTC inclusive",
      "Cohort",
      "Metric",
      "Value",
      "Unit",
      "Numerator",
      "Denominator",
      "Note",
    ],
  ];
  const submissions = "Visible submissions",
    posts = "Visible published postings";
  const add = (
    cohort,
    name,
    value,
    unit,
    note,
    numerator = "",
    denominator = "",
  ) =>
    rows.push([
      since,
      cutoff,
      cohort,
      name,
      value ?? "",
      unit,
      numerator,
      denominator,
      note,
    ]);
  function ratio(cohort, name, n, d, note, reason) {
    add(
      cohort,
      name,
      d ? (100 * n) / d : null,
      "percent",
      d ? note : reason,
      n,
      d,
    );
  }
  add(
    submissions,
    "Submitted",
    submitted,
    "applications",
    "Each submission counts separately",
  );
  add(
    submissions,
    "Missing history",
    missing,
    "applications",
    "No events from submission through cutoff",
  );
  ratio(
    submissions,
    "History coverage",
    recorded,
    submitted,
    "At least one recorded event",
    "No submissions",
  );
  for (const { key, current, reached } of data.stages) {
    ratio(
      submissions,
      "Current " + key,
      current,
      submitted,
      "Exclusive current status",
      "No submissions",
    );
    ratio(
      submissions,
      "Reached " + key,
      reached,
      recorded ? submitted : 0,
      missing
        ? "Recorded minimum across submissions. Some history is missing"
        : "Once per stage across submissions",
      submitted ? "No recorded history" : "No submissions",
    );
  }
  for (const { label, base, numerator, unmatched, unpaired } of pairs) {
    ratio(
      submissions,
      label,
      numerator,
      base,
      label === "Offer to join"
        ? "Recorded join after offer. Acceptance is not measured"
        : "Earlier stage must precede later stage",
      "No recorded source stage",
    );
    add(
      submissions,
      label + " without recorded progression",
      base ? unmatched : null,
      "applications",
      base
        ? "May include open applications or skipped stages"
        : "No recorded source stage",
    );
    add(
      submissions,
      label + " unpaired",
      unpaired,
      "applications",
      "Later stage with no matching earlier event",
    );
  }
  add(
    submissions,
    "First change recorded",
    response.changed,
    "applications",
    "Includes withdrawals",
  );
  add(
    submissions,
    "Median to first change",
    response.median_hours,
    "hours",
    response.changed ? "Changed submissions only" : "No recorded changes",
  );
  add(
    submissions,
    "Waiting",
    response.waiting,
    "applications",
    "Still applied with no recorded change and an applied event",
  );
  add(
    submissions,
    "Waiting over seven days",
    response.overdue,
    "applications",
    "Strictly over 168 hours",
  );
  add(
    submissions,
    "Oldest waiting",
    response.oldest_hours,
    "hours",
    response.waiting ? "Since submission" : "No confirmed waiting submissions",
  );
  add(
    submissions,
    "Unknown first change",
    submitted - response.changed - response.waiting,
    "applications",
    "Neither changed nor confirmed waiting",
  );
  const { posted_jobs, jobs_with_applications, post_applications } = postings;
  add(
    posts,
    "Posted",
    posted_jobs,
    "jobs",
    "Published in window. Includes closed postings and excludes drafts",
  );
  add(
    posts,
    "No applications",
    posted_jobs - jobs_with_applications,
    "jobs",
    "No visible submissions since publication",
  );
  add(
    posts,
    "Applications per posting",
    posted_jobs ? post_applications / posted_jobs : null,
    "applications per job",
    posted_jobs ? "Excludes submissions before publication" : "No postings",
    post_applications,
    posted_jobs,
  );
  add(
    posts,
    "Postings with applications",
    jobs_with_applications,
    "jobs",
    "Counts each posting once",
  );
  add(
    posts,
    "Postings with a recorded join",
    speed.joined_jobs,
    "jobs",
    "Counts each posting once",
  );
  add(
    posts,
    "Median to first application",
    speed.median_application_hours,
    "hours",
    jobs_with_applications
      ? "From publication for postings with applications"
      : "No qualifying submissions",
  );
  add(
    posts,
    "Median to first join",
    speed.median_join_hours,
    "hours",
    speed.joined_jobs
      ? "From publication for postings with a recorded join"
      : "No qualifying joins",
  );
  for (const { day, eligible, applied, joined } of speed.milestones) {
    for (const [event, n] of [
      ["Application", applied],
      ["Join", joined],
    ]) {
      ratio(
        posts,
        event + " by day " + day,
        n,
        eligible,
        "Only postings old enough for this deadline",
        "No eligible postings",
      );
    }
  }
  return rows.map((row) => row.join(",")).join("\r\n") + "\r\n";
}
