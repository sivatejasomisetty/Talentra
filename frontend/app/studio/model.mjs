// Assign each simulated application once, retaining its original status and submission month.
export function allocate(cells) {
  const names = [
    "Software",
    "Hardware",
    "Data & AI",
    "Operations",
    "Finance",
    "Design",
    "Sales",
  ];
  let seed = 410;
  const series = new Map();
  for (const [date, source, status, n] of cells) {
    const month = date.slice(0, 7);
    const m = Number(month.slice(5));
    const weights = [
      32 + m / 2,
      source === "campus" ? 26 : 12,
      14 + m / 3,
      10,
      m < 4 ? 15 : 8,
      6,
      source === "direct" ? 15 : 8,
    ];
    const total = weights.reduce((a, b) => a + b, 0);
    for (let i = 0; i < n; i++) {
      seed = (seed * 16807) % 2147483647;
      let x = (total * seed) / 2147483647,
        k = 0;
      while (x >= weights[k]) x -= weights[k++];
      const label = names[k],
        key = month + label;
      if (!series.has(key))
        series.set(key, { month, label, value: 0, joined: 0 });
      const row = series.get(key);
      row.value++;
      if (status === "joined") row.joined++;
    }
  }
  return [...series.values()];
}
