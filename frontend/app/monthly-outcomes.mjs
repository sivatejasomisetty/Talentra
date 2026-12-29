// A row is a disjoint job family or source/status cell, never a person.
export function outcomes(rows, snapshot, window) {
  const at = new Date(snapshot);
  const start =
    typeof window === "number"
      ? new Date(
          Date.UTC(at.getUTCFullYear(), at.getUTCMonth() + 1 - window, 1),
        )
      : new Date(window + "T00:00:00Z");
  const points = [];
  const index = new Map();
  for (
    let date = new Date(
      Date.UTC(start.getUTCFullYear(), start.getUTCMonth(), 1),
    );
    date <= at;
    date.setUTCMonth(date.getUTCMonth() + 1)
  ) {
    const key = date.toISOString().slice(0, 7);
    const next = Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 1);
    const point = {
      key,
      label: date.toLocaleDateString("en-US", {
        month: "short",
        year: "numeric",
        timeZone: "UTC",
      }),
      partial: date < start || at.getTime() < next - 1,
      value: 0,
      joined: 0,
    };
    points.push(point);
    index.set(key, point);
  }
  let value = 0,
    joined = 0;
  for (const row of rows) {
    const point = index.get(row.month);
    if (!point) continue;
    if (
      !Number.isSafeInteger(row.value) ||
      !Number.isSafeInteger(row.joined) ||
      row.joined < 0 ||
      row.joined > row.value
    )
      throw Error("Invalid monthly application counts");
    point.value += row.value;
    point.joined += row.joined;
    value += row.value;
    joined += row.joined;
  }
  const rate = (j, v) => (v ? (100 * j) / v : null);
  return {
    points: points.map((p) => ({ ...p, rate: rate(p.joined, p.value) })),
    value,
    joined,
    rate: rate(joined, value),
  };
}
