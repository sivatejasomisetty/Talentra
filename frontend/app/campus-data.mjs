export const outcomes = {
  eligible: "Eligible",
  opted_in: "Opted in",
  placed: "Placed",
  opted_out: "Opted out",
  ineligible: "Ineligible",
};
export function validateCampus(data) {
  const count = (n) => Number.isSafeInteger(n) && n >= 0;
  const valid = (v) => {
    if (!v) throw Error("Inconsistent placement report");
  };
  valid(
    data && data.tenant_name && Number.isFinite(Date.parse(data.snapshot_at)),
  );
  const { applications, students, employers, joined_students, stages, drives } =
    data;
  valid([applications, students, employers, joined_students].every(count));
  valid(stages && typeof stages === "object" && !Array.isArray(stages));
  const values = Object.values(stages);
  valid(
    values.every(count) && values.reduce((a, b) => a + b, 0) === applications,
  );
  const joined = stages.joined ?? 0;
  valid(
    students <= applications &&
      employers <= applications &&
      joined_students <= students &&
      joined_students <= joined,
  );
  valid(
    Boolean(students) === Boolean(applications) &&
      Boolean(employers) === Boolean(applications) &&
      Boolean(joined) === Boolean(joined_students),
  );
  valid(students - joined_students <= applications - joined);
  valid(
    Array.isArray(drives) &&
      new Set(drives.map((d) => d.id)).size === drives.length,
  );
  for (const d of drives) {
    const parts = Object.keys(outcomes).map((k) => d[k]);
    valid(
      d.id &&
        d.title &&
        ["open", "completed", "draft", "closed", "cancelled"].includes(
          d.drive_status,
        ),
    );
    valid(
      count(d.assessed) &&
        parts.every(count) &&
        parts.reduce((a, b) => a + b, 0) === d.assessed,
    );
    for (const t of [d.registration_start, d.registration_end, d.drive_date])
      valid(t === null || Number.isFinite(Date.parse(t)));
    valid(
      !d.registration_start ||
        !d.registration_end ||
        Date.parse(d.registration_start) <= Date.parse(d.registration_end),
    );
  }
}
export function registration(d, snapshot) {
  if (d.drive_status !== "open") return d.drive_status;
  if (
    d.registration_start &&
    Date.parse(snapshot) < Date.parse(d.registration_start)
  )
    return "Opening soon";
  if (
    d.registration_end &&
    Date.parse(snapshot) >= Date.parse(d.registration_end)
  )
    return "Registration ended";
  return "Open";
}
