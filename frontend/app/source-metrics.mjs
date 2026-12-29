export function bySource(cells) {
  const rows = new Map();
  for (const [, label, stage, count] of cells) {
    const row = rows.get(label) ?? { label, value: 0, joined: 0 };
    row.value += count;
    if (stage === "joined") row.joined += count;
    rows.set(label, row);
  }
  return [...rows.values()]
    .filter((r) => r.value)
    .sort((a, b) => b.value - a.value);
}

export function compareSources(rows, measure) {
  const total = rows.reduce((n, r) => n + r.value, 0);
  const joined = rows.reduce((n, r) => n + r.joined, 0);
  const reference = total && measure === "rate" ? joined / total : null;
  const series = rows.map((row) => {
    const numerator = measure === "volume" ? row.value : row.joined;
    const denominator =
      measure === "volume" ? total : measure === "share" ? joined : row.value;
    return {
      ...row,
      numerator,
      denominator,
      ratio: denominator ? numerator / denominator : null,
    };
  });
  return { series, reference, total, joined };
}
