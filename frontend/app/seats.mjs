// The API selects a period only when it contains the transaction timestamp.
export function seatUsage(licences, asOf) {
  const cutoff = Date.parse(asOf);
  if (!Array.isArray(licences) || !Number.isFinite(cutoff)) return null;
  const ids = new Set();
  const totals = {
    occupied: 0,
    capacity: 0,
    available: 0,
    uncovered: 0,
    excess: 0,
  };
  const plans = [];
  for (const row of licences) {
    if (
      !row ||
      typeof row.id !== "string" ||
      !row.id ||
      ids.has(row.id) ||
      !["active", "suspended", "expired"].includes(row.status) ||
      typeof row.plan_name !== "string" ||
      !row.plan_name.trim() ||
      !Number.isSafeInteger(row.occupied) ||
      row.occupied < 0 ||
      !Number.isSafeInteger(row.maximum_users) ||
      row.maximum_users < 1 ||
      !Number.isSafeInteger(row.maximum_devices_per_user) ||
      row.maximum_devices_per_user < 1 ||
      (row.period_end !== null && !(Date.parse(row.period_end) > cutoff))
    )
      return null;
    ids.add(row.id);
    const active = row.status === "active";
    const covered = active && row.period_end !== null;
    if (active) {
      totals.occupied += row.occupied;
      totals.capacity += row.maximum_users;
    }
    if (covered)
      totals.available += Math.max(0, row.maximum_users - row.occupied);
    else totals.uncovered += row.occupied;
    const excess = Math.max(0, row.occupied - row.maximum_users);
    totals.excess += excess;
    plans.push({
      ...row,
      covered,
      review: excess > 0 || (!covered && row.occupied > 0),
    });
  }
  if (!Object.values(totals).every(Number.isSafeInteger)) return null;
  return { ...totals, plans };
}
