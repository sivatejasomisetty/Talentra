// Public structural evidence only. Never merge benchmark rows with tenant KPIs.
const counts = (values) =>
  values.every((n) => Number.isSafeInteger(n) && n >= 0);

export function indicators(audit, market) {
  const {
    applications,
    jobs,
    profiles,
    applicants,
    broken,
    missing,
    unassigned,
  } = audit;
  if (
    !counts([
      applications,
      jobs,
      profiles,
      applicants,
      broken,
      missing,
      unassigned,
    ]) ||
    applicants > Math.min(profiles, applications) ||
    broken > applications ||
    missing > applications ||
    unassigned > jobs ||
    (applications && !jobs)
  )
    throw new Error("Invalid scorecard audit");
  let joined = 0,
    applied = 0,
    rejected = 0,
    total = 0;
  for (const [, , , n, j, a, r] of market.rows) {
    if (!counts([n, j, a, r]) || j + a + r > n)
      throw new Error("Invalid status allocation");
    total += n;
    joined += j;
    applied += a;
    rejected += r;
  }
  if (total !== applications) throw new Error("Unreconciled scorecard");
  return [
    {
      title: "Currently joined",
      numerator: joined,
      denominator: applications,
      unit: "applications",
      meaning:
        "Current status at capture. An applicant can have several applications.",
      action: "Use ordered offer and join events before reporting conversion.",
    },
    {
      title: "Still at applied",
      numerator: applied,
      denominator: applications,
      unit: "applications",
      meaning:
        "Current status alone cannot establish queue age or a missed deadline.",
      action:
        "Compare submission age and first response within the assigned job.",
    },
    {
      title: "Currently rejected",
      numerator: rejected,
      denominator: applications,
      unit: "applications",
      meaning:
        "Current rejections among submissions, including undecided applications in the denominator.",
      action:
        "Compare mature cohorts for the same role and source before changing screening.",
    },
    {
      title: "Distinct applicants",
      numerator: applicants,
      denominator: profiles,
      unit: "profiles",
      meaning:
        "Profiles with at least one application in this capture. Synthetic participation cannot establish retention.",
      action:
        "Measure returning activity on a dated registration cohort with a full observation window.",
    },
    {
      title: "Applications with history",
      numerator: applications - missing,
      denominator: applications,
      unit: "applications",
      meaning:
        "At least one history event exists. Event order and completeness require separate tests.",
      action: missing
        ? "Investigate missing events before computing stage rates."
        : "Validate repeated, skipped and out-of-order stages.",
    },
    {
      title: "Jobs with a team",
      numerator: jobs - unassigned,
      denominator: jobs,
      unit: "jobs",
      meaning:
        "Jobs with an active team member. Access still depends on the individual assignment.",
      action: unassigned
        ? "Route unassigned jobs to the workspace owner."
        : "Revoke an assignment and test the next request.",
    },
    {
      title: "Invalid links",
      numerator: broken,
      denominator: applications,
      unit: "applications",
      meaning:
        "Candidate or tenant linkage failures in the captured audit. A small nonzero count still matters.",
      action: broken
        ? "Stop publication and reconcile the affected links."
        : "Test cross-tenant reads and writes under the runtime role.",
    },
  ];
}

export function percent(n, d) {
  if (!d) return "—";
  if (n > 0 && n / d < 0.0001) return "<0.01%";
  if (n < d && n / d > 0.9999) return ">99.99%";
  return ((100 * n) / d).toFixed(2) + "%";
}
