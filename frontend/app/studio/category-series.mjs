import { utc } from "../export-time.mjs";

// The API returns one row per nonempty UTC month and title family. A missing
// family/month inside the observed interval therefore contributes zero.
function ordinal(month) {
  return Number(month.slice(0, 4)) * 12 + Number(month.slice(5)) - 1;
}
function monthKey(n) {
  return (
    String(Math.floor(n / 12)).padStart(4, "0") +
    "-" +
    String((n % 12) + 1).padStart(2, "0")
  );
}
export function calendar(rows, cutoff) {
  const labels = [...new Set(rows.map((r) => r.label))].sort();
  const byKey = new Map(rows.map((r) => [r.month + r.label, r]));
  if (!rows.length) return { months: [], labels, cells: [] };
  const observed = rows.map((r) => r.month).sort();
  const first = ordinal(observed[0]);
  const last = ordinal(cutoff || observed.at(-1));
  const months = Array.from({ length: last - first + 1 }, (_, i) =>
    monthKey(first + i),
  );
  const cells = months.flatMap((month) =>
    labels.map(
      (label) =>
        byKey.get(month + label) || { month, label, value: 0, joined: 0 },
    ),
  );
  return { months, labels, cells };
}

export function sameCategories(before, after) {
  if (before.length !== after.length) return false;
  const index = new Map(before.map((r) => [r.month + r.label, r]));
  return after.every(({ month, label, value, joined }) => {
    const old = index.get(month + label);
    return old?.value === value && old.joined === joined;
  });
}

export function categoryCsv(cells, report) {
  const extra = report ? [report.report_role, utc(report.snapshot_at)] : [];
  return [
    "Month UTC,Category,Applications,Marked joined" +
      (report ? ",Report role,Snapshot UTC" : ""),
    ...cells.map((r) =>
      [
        r.month,
        '"' + r.label.replace(/^[=+@\-\s]/, "'$&").replaceAll('"', '""') + '"',
        r.value,
        r.joined,
        ...extra,
      ].join(","),
    ),
  ].join("\r\n");
}

// Compare only full calendar months. A new series or an empty baseline
// carries no defensible percentage change.
export function comparison(current, previous, metric, cutoff) {
  if (current.month === cutoff)
    return "Month in progress · change available after close";
  if (!previous) return "First observed month";
  const baseline = previous[metric];
  const difference = current[metric] - baseline;
  const delta = difference.toLocaleString("en-US", {
    signDisplay: "exceptZero",
  });
  const rate = baseline
    ? (difference / baseline).toLocaleString("en-US", {
        style: "percent",
        signDisplay: "exceptZero",
        maximumFractionDigits: 1,
      })
    : "no prior volume";
  return delta + " vs " + previous.month + " · " + rate;
}
