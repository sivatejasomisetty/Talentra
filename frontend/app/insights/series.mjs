import { scenario } from "../benchmark/scenario.mjs";
import { edges, ageSummary } from "../job-age.mjs";
const day = 86400000;
export const iso = (t) => new Date(t).toISOString().slice(0, 10);
export const shift = (date, n) => iso(Date.parse(date) + n * day);
export const span = (from, to) => 1 + (Date.parse(to) - Date.parse(from)) / day;
export const units = {
  2: "days",
  9: "hours",
  10: "ratio",
  12: "count",
  13: "count",
  21: "count",
  22: "count",
  25: "days",
  32: "stars",
  33: "hours",
  37: "INR",
  38: "INR",
  39: "INR",
  40: "credits",
  46: "count",
  49: "hours",
};
const stocks = new Set([11, 13, 15, 16, 20, 22, 23, 34, 36, 38, 42, 45]);
const durations = new Set([2, 9, 25, 33, 49]);
export const method = (id) =>
  durations.has(id)
    ? "Median of observations"
    : stocks.has(id)
      ? [13, 22, 23, 34, 38, 42].includes(id)
        ? "Trailing 30 days at period end"
        : "Snapshot at period end"
      : id === 37
        ? "Collections less refunds"
        : units[id] === "count" || [39, 40].includes(id)
          ? "Sum over period"
          : "Ratio of totals";
const number = new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 });
const money = new Intl.NumberFormat("en-IN", { maximumFractionDigits: 0 });
export function format(id, v) {
  if (v == null) return "—";
  const unit = units[id];
  if (!unit) return v.toFixed(2) + "%";
  if (unit === "INR") return "₹" + money.format(v);
  return (
    number.format(v) +
    ({ days: " d", hours: " h", stars: " / 5", credits: " cr" }[unit] || "")
  );
}
export function aggregate(id, days) {
  const data = stocks.has(id) ? days.slice(-1) : days;
  let a = 0,
    b = 0;
  const hist = new Map();
  for (const row of data) {
    const [x, y] = row.values[id];
    if (durations.has(id)) {
      for (const [value, count] of x) {
        hist.set(value, (hist.get(value) || 0) + count);
        a += count;
      }
    } else {
      a += x;
      b += y || 0;
    }
  }
  let value = null;
  if (data.length) {
    if (durations.has(id)) {
      if (a) {
        const pairs = [...hist].sort(([x], [y]) => x - y);
        const at = (k) => {
          for (const [v, n] of pairs) {
            k -= n;
            if (k < 0) return v;
          }
        };
        value = (at(Math.floor((a - 1) / 2)) + at(Math.floor(a / 2))) / 2;
      }
    } else if (id === 37) value = a - b;
    else if ([10, 32, 38].includes(id) || !units[id])
      value = b ? (a / b) * (units[id] ? 1 : 100) : null;
    else value = a;
  }
  return { a, b, value };
}

// Replay simulated posting cohorts. A job ages until its close day and can
// receive its first submission only once. The first 120 days seed older stock.
function simulateOpenJobs() {
  let seed = 5523,
    inventory = [];
  const next = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  function snapshot(day, postings, lifetime, interest) {
    inventory = inventory.filter((job) => day < job.close);
    for (let n = 0; n < postings; n++) {
      const close =
        day + Math.min(120, Math.ceil(3 - lifetime * Math.log(next())));
      const first =
        next() < 0.08
          ? Infinity
          : day + Math.floor(-interest * Math.log(next()));
      inventory.push({ day, close, first });
    }
    const bands = edges.map((start_day) => ({
      start_day,
      jobs: 0,
      without_applications: 0,
    }));
    for (const job of inventory) {
      // Publications take place at noon. The snapshot is at end of day.
      const age = day - job.day;
      const band =
        bands[age >= 90 ? 4 : age >= 60 ? 3 : age >= 30 ? 2 : age >= 7 ? 1 : 0];
      band.jobs++;
      if (job.first > day) band.without_applications++;
    }
    return bands;
  }
  for (let day = -120; day < 0; day++) snapshot(day, 44, 24, 4);
  return snapshot;
}

// Simulated facts only. The submission cohorts match the public hiring page.
// Duration bins preserve counts so medians are never averaged across days.
export function build(at) {
  const { cells, cohorts } = scenario(at);
  const byDay = new Map();
  for (const [date, source, counts] of cohorts) {
    if (!byDay.has(date))
      byDay.set(date, {
        steps: Array(6).fill(0),
        rejected: 0,
        consultant: 0,
        placed: 0,
      });
    const item = byDay.get(date);
    item.sources ??= {};
    item.sources[source] = [...counts, 0];
    counts.forEach((v, i) => (item.steps[i] += v));
    if (source === "consultant") {
      item.consultant = counts[0];
      item.placed = counts[5];
    }
  }
  for (const [date, source, status, n] of cells)
    if (status === "rejected") {
      byDay.get(date).rejected += n;
      byDay.get(date).sources[source][6] += n;
    }
  let seed = 8934;
  const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  let profiles = 41000;
  const openSnapshot = simulateOpenJobs();
  const history = [];
  for (const [date, { steps, rejected, consultant, placed }] of byDay) {
    const [apps, screen, short, interviews, offers, joins] = steps;
    const i = history.length,
      age = 364 - i;
    const rate = (n, p) => Math.round(n * Math.min(1, Math.max(0, p)));
    const wave = (p, delta = 0.06) =>
      p + delta * (Math.sin(i / 19 + p * 22) + rnd() - 0.5);
    const sample = (n) => Math.round(n * (0.68 + 0.5 * rnd() + i / 1500));
    const bins = (n, base) => {
      const center = Math.max(1, Math.round(base * wave(1, 0.23)));
      const q = Math.floor(n / 4);
      return [
        [
          [Math.round(center * 0.5), q],
          [center, n - 2 * q],
          [Math.round(center * 1.9), q],
        ],
      ];
    };
    const jobs = sample(48),
      positions = Math.max(jobs * 2, joins),
      lifetime = sample(24);
    const registered = sample(329),
      search = sample(2400),
      alerts = sample(700),
      tests = sample(100);
    profiles += registered;
    const checked = sample(17),
      verified = rate(checked, wave(0.82)),
      views = sample(526),
      contacts = sample(86),
      decided = sample(28);
    const previous = sample(480),
      active = sample(615);
    const gigApps = sample(182),
      accepted = rate(gigApps, wave(0.46)),
      due = age > 2 ? accepted : 0,
      done = rate(due, wave(0.9, 0.04)),
      ratings = rate(done, 0.71);
    const workers = sample(1020),
      attempts = sample(112),
      success = rate(attempts, wave(0.93, 0.025));
    const gross = success * sample(1560),
      refund = rate(gross, wave(0.039, 0.018));
    const renewal = sample(34),
      licenses = sample(720),
      sent = sample(2981),
      logins = sample(5400),
      sync = sample(2900);
    const trailing = history
      .slice(-29)
      .reduce((s, r) => s + r.values[37][0] - r.values[37][1], gross - refund);
    const fillTimes = bins(joins, 34),
      responseTimes = bins(screen, 27);
    const jobAges = openSnapshot(i, jobs, lifetime, 15 * wave(0.27));
    const { older, total } = ageSummary(jobAges, 30);
    const values = [
      null,
      [short, screen],
      fillTimes,
      [joins, positions],
      [joins, offers],
      [short, apps],
      [offers, interviews],
      [joins + rate(offers - joins, age < 15 ? 0.12 : 0.42), offers],
      [rejected, apps],
      responseTimes,
      [apps, jobs],
      [older, total],
      [registered],
      [rate(profiles, wave(0.32))],
      age >= 30 ? [rate(registered, wave(0.37)), registered] : [0, 0],
      [rate(profiles, wave(0.68, 0.025)), profiles],
      [rate(profiles, wave(0.74, 0.03)), profiles],
      [rate(tests, wave(0.64)), tests],
      age >= 7 ? [rate(search, wave(0.17, 0.04)), search] : [0, 0],
      [rate(alerts, wave(0.065, 0.02)), alerts],
      [rate(profiles, wave(0.017, 0.004)), profiles],
      [sample(13)],
      [active],
      [Math.min(active, rate(previous, wave(0.63))), previous],
      [verified, checked],
      bins(verified, 4),
      [rate(views, wave(0.21)), views],
      [rate(contacts, wave(0.28)), contacts],
      [rate(decided, wave(0.59)), decided],
      [placed, consultant],
      [accepted, gigApps],
      [done, due],
      [rate(ratings * 5, wave(0.86, 0.04)), ratings],
      bins(accepted, 9),
      [rate(workers, wave(0.41)), workers],
      [rate(accepted, wave(0.21)), accepted],
      [rate(workers, wave(0.021, 0.007)), workers],
      [gross, refund],
      i >= 29 ? [trailing, sample(436)] : [0, 0],
      [sample(34000)],
      [sample(7210)],
      [rate(renewal, wave(0.83)), renewal],
      [rate(licenses, wave(0.048, 0.018)), licenses],
      [success, attempts],
      [refund, gross],
      [rate(licenses * 8, wave(0.72)), licenses * 8],
      [sample(8)],
      [rate(logins, wave(0.042, 0.019)), logins],
      [rate(sent, wave(0.972, 0.015)), sent],
      bins(sample(41), 16),
      [rate(sync, wave(0.011, 0.006)), sync],
    ];
    history.push({ date, values, jobAges, sources: byDay.get(date).sources });
  }
  return history;
}
export function summarize(id, rows, prior) {
  const now = aggregate(id, rows),
    before = aggregate(id, prior.length === rows.length ? prior : []);
  const delta =
    now.value == null || before.value == null ? null : now.value - before.value;
  const size =
    rows.length > 100 ? Math.ceil(rows.length / 12) : rows.length > 32 ? 7 : 1;
  const trend = [];
  for (let i = 0; i < rows.length; i += size) {
    const part = rows.slice(i, i + size);
    trend.push({
      start: part[0].date,
      end: part.at(-1).date,
      ...aggregate(id, part),
      prior:
        prior.length === rows.length
          ? aggregate(id, prior.slice(i, i + size)).value
          : null,
    });
  }
  return { now, before, delta, trend, size, channels: breakdown(id, rows) };
}

// Indexes are submitted, screened, shortlisted, interviewed, offered, joined and rejected.
function breakdown(id, rows) {
  const pair = { 1: [2, 1], 4: [5, 4], 5: [2, 0], 6: [4, 3], 8: [6, 0] }[id];
  if (!pair || !rows.length) return [];
  return Object.keys(rows[0].sources)
    .map((source) => {
      const total = (index) =>
        rows.reduce((sum, row) => sum + row.sources[source][index], 0);
      const a = total(pair[0]),
        b = total(pair[1]);
      return { source, a, b, value: b ? (100 * a) / b : null };
    })
    .sort((x, y) => (y.value ?? -1) - (x.value ?? -1));
}
