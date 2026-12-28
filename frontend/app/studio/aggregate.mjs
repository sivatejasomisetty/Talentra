// Only use the title breakdown when its job counts and every monthly bucket
// agree with this exact capture. A newer local report can stand on its own.
export function matchesArchive(snapshot, archive) {
  if (
    !archive ||
    snapshot.at !== archive.at ||
    snapshot.cells.length !== archive.checkedCells ||
    snapshot.jobs !== archive.jobs.reduce((sum, row) => sum + row[3], 0)
  )
    return false;
  const positive = (n) => Number.isSafeInteger(n) && n > 0;
  const roles = new Set(archive.jobs.map((row) => row.slice(0, 3).join("|")));
  if (
    roles.size !== archive.jobs.length ||
    archive.jobs.some((row) => !positive(row[3]))
  )
    return false;
  const remaining = new Map();
  for (const [day, source, status, n] of snapshot.cells) {
    const key = [day.slice(0, 7), source, status].join("|");
    remaining.set(key, (remaining.get(key) || 0) + n);
  }
  const seen = new Set();
  for (const row of archive.rows) {
    const [month, , , , source, status, n] = row;
    const id = row.slice(0, 6).join("|");
    const key = [month, source, status].join("|");
    if (
      seen.has(id) ||
      !roles.has(row.slice(1, 4).join("|")) ||
      !positive(n) ||
      (remaining.get(key) || 0) < n
    )
      return false;
    seen.add(id);
    remaining.set(key, remaining.get(key) - n);
  }
  return [...remaining.values()].every((n) => n === 0);
}
