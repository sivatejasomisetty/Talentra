export const growth = ({ prior, current }) => (100 * (current - prior)) / prior;
export const change = (n) =>
  n.toLocaleString("en-US", {
    signDisplay: "exceptZero",
    maximumFractionDigits: 1,
    minimumFractionDigits: 1,
  }) + "%";

// Keep x continuous. Move colliding dots to the next available vertical lane
// so that even tightly clustered changes have distinct pointer targets.
export function layout(data, width) {
  const rows = Object.entries(data)
    .map(([name, point]) => ({ name, ...point, delta: growth(point) }))
    .sort(
      (a, b) =>
        a.delta - b.delta || (a.name === b.name ? 0 : a.name < b.name ? -1 : 1),
    );
  const limit = Math.max(
    20,
    Math.ceil(Math.max(...rows.map((row) => Math.abs(row.delta))) / 10) * 10,
  );
  const step = 25;
  const tracks = [];
  for (const row of rows) {
    row.x = 16 + ((width - 32) * (row.delta + limit)) / (2 * limit);
    let lane = tracks.findIndex((x) => row.x - x >= step);
    if (lane < 0) lane = tracks.length;
    tracks[lane] = row.x;
    row.y = 16 + lane * step;
  }
  return { rows, limit, height: Math.max(4, tracks.length) * step + 8 };
}

export const initialCities = ["Bengaluru", "Hyderabad / Secunderabad"];
export function readPair(params, data) {
  const pair = [params.get("base"), params.get("peer")];
  return pair[0] !== pair[1] &&
    pair.every((name) => name && Object.hasOwn(data, name))
    ? pair
    : initialCities;
}

export function replaceCity(pair, at, name) {
  if (pair[1 - at] === name) return [pair[1], pair[0]];
  return pair.map((city, index) => (index === at ? name : city));
}
