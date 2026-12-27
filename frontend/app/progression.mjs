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
  return pairs.map(([label, source, target, key]) => {
    const numerator = data[key],
      base = reached[source];
    if (!count(numerator) || numerator > Math.min(base, reached[target]))
      fail();
    return { label, base, numerator, unpaired: reached[target] - numerator };
  });
}
export const percent = (n, d) =>
  d
    ? ((100 * n) / d).toLocaleString("en-US", { maximumFractionDigits: 2 }) +
      "%"
    : "Unavailable";
