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
  return pairs.map(([label, source, target, key]) => {
    const numerator = data[key],
      base = reached[source];
    if (!count(numerator) || numerator > Math.min(base, reached[target]))
      fail();
    return { label, base, numerator, unpaired: reached[target] - numerator };
  });
}
export function percent(n, d) {
  if (!d) return "Unavailable";
  const value = (100 * n) / d;
  if (n > 0 && value < 0.01) return "<0.01%";
  if (n < d && value > 99.99) return ">99.99%";
  return value.toLocaleString("en-US", { maximumFractionDigits: 2 }) + "%";
}
