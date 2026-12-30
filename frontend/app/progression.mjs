const expected = [
  "applied",
  "screening",
  "shortlisted",
  "interview",
  "offered",
  "joined",
  "rejected",
  "withdrawn",
];
const pairs = [
  ["Screen to shortlist", "screening", "shortlisted", "screen_to_shortlist"],
  [
    "Shortlist to interview",
    "shortlisted",
    "interview",
    "shortlist_to_interview",
  ],
  ["Interview to offer", "interview", "offered", "interview_to_offer"],
  ["Offer to join", "offered", "joined", "offer_to_join"],
];
export function rates(data, tenant, days) {
  const fail = () => {
    throw Error("Inconsistent progression report");
  };
  const count = (n) => Number.isSafeInteger(n) && n >= 0;
  if (
    data?.tenant_id !== tenant ||
    !count(data.submitted) ||
    !count(data.missing) ||
    data.missing > data.submitted ||
    Date.parse(data.as_of) - Date.parse(data.since) !== days * 86400000 ||
    !Array.isArray(data.stages) ||
    data.stages.length !== expected.length
  )
    fail();
  const reached = {};
  let sum = 0;
  data.stages.forEach(({ key, current, reached: n }, i) => {
    if (
      key !== expected[i] ||
      !count(current) ||
      !count(n) ||
      n > data.submitted - data.missing
    )
      fail();
    reached[key] = n;
    sum += current;
  });
  if (sum !== data.submitted) fail();
  if (!data.response || !data.postings) fail();
  const { changed, waiting, overdue, median_hours, oldest_hours } =
    data.response;
  const { posted_jobs, post_applications, jobs_with_applications } =
    data.postings;
  const duration = (n, hours) =>
    n
      ? Number.isFinite(hours) && hours >= 0 && hours <= days * 24
      : hours === null;
  if (
    ![
      changed,
      waiting,
      overdue,
      posted_jobs,
      post_applications,
      jobs_with_applications,
    ].every(count) ||
    changed + waiting > data.submitted - data.missing ||
    waiting > Math.min(data.stages[0].current, reached.applied) ||
    overdue > waiting ||
    !duration(changed, median_hours) ||
    !duration(waiting, oldest_hours) ||
    overdue > 0 !== oldest_hours > 168 ||
    jobs_with_applications > Math.min(posted_jobs, post_applications) ||
    (jobs_with_applications === 0) !== (post_applications === 0) ||
    post_applications > data.submitted
  )
    fail();
  // Each deadline uses only postings old enough for that full interval.
  // Eligibility only shrinks. A job that met an earlier deadline either
  // retains that result or becomes too young for the longer interval.
  const speed = data.speed;
  if (
    !Array.isArray(speed?.milestones) ||
    speed.milestones.length !== 4 ||
    !count(speed.joined_jobs) ||
    speed.joined_jobs > Math.min(jobs_with_applications, reached.joined) ||
    !duration(jobs_with_applications, speed.median_application_hours) ||
    !duration(speed.joined_jobs, speed.median_join_hours)
  )
    fail();
  let previous = { eligible: posted_jobs, applied: 0, joined: 0 };
  for (const [i, deadline] of [7, 14, 30, 60].entries()) {
    const point = speed.milestones[i];
    const { eligible, applied, joined } = point || {};
    if (
      point?.day !== deadline ||
      ![eligible, applied, joined].every(count) ||
      eligible > previous.eligible ||
      (deadline > days && eligible !== 0) ||
      applied > Math.min(eligible, jobs_with_applications) ||
      joined > Math.min(applied, speed.joined_jobs) ||
      eligible - applied > previous.eligible - previous.applied ||
      eligible - joined > previous.eligible - previous.joined
    )
      fail();
    previous = point;
  }
  return pairs.map(([label, source, target, key]) => {
    const numerator = data[key],
      base = reached[source];
    if (!count(numerator) || numerator > Math.min(base, reached[target]))
      fail();
    return {
      label,
      base,
      numerator,
      unmatched: base - numerator,
      unpaired: reached[target] - numerator,
    };
  });
}
export function percent(n, d) {
  if (!d) return "Unavailable";
  const value = (100 * n) / d;
  if (n > 0 && value < 0.01) return "<0.01%";
  if (n < d && value > 99.99) return ">99.99%";
  return value.toLocaleString("en-US", { maximumFractionDigits: 2 }) + "%";
}
