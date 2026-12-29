import { checkAge } from "./job-age.mjs";
import { utc } from "./export-time.mjs";
export const validateOverview = (data, expectedRole) => {
  if (
    !data ||
    data.scope !== "tenant" ||
    typeof data.tenant_id !== "string" ||
    !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(
      data.tenant_id,
    ) ||
    !data.metrics ||
    !data.data_quality ||
    typeof data.snapshot_at !== "string" ||
    !Number.isFinite(Date.parse(data.snapshot_at))
  ) {
    throw new Error(
      "The analytics API returned an invalid workspace response.",
    );
  }
  if (expectedRole !== undefined && data.report_role !== expectedRole)
    throw Error("Unexpected report role");
  const assigned = data.report_role === "recruiter";
  if (
    assigned &&
    (data.metrics.registered_candidates !== null ||
      data.registrations_by_month?.length !== 0)
  )
    throw Error("Unexpected workspace affiliation data");
  const countFields = [
    ...(assigned ? [] : ["registered_candidates"]),
    "total_jobs",
    "published_jobs",
    "applications",
    "unique_applicants",
    "unique_joined_applicants",
    "joined",
    "applications_last_30_days",
  ];
  for (const field of countFields) {
    if (!Number.isSafeInteger(data.metrics[field]) || data.metrics[field] < 0) {
      throw new Error(`Analytics field "${field}" is missing or invalid.`);
    }
  }
  if (
    !Number.isFinite(data.metrics.applications_per_job) ||
    data.metrics.applications_per_job < 0 ||
    (data.metrics.median_days_to_join !== null &&
      (!Number.isFinite(data.metrics.median_days_to_join) ||
        data.metrics.median_days_to_join < 0)) ||
    !Number.isSafeInteger(
      data.data_quality.applications_missing_status_history,
    ) ||
    data.data_quality.applications_missing_status_history < 0 ||
    data.metrics.published_jobs > data.metrics.total_jobs ||
    (data.metrics.applications > 0 && !data.metrics.total_jobs) ||
    Boolean(data.metrics.unique_applicants) !==
      Boolean(data.metrics.applications) ||
    data.metrics.unique_applicants > data.metrics.applications ||
    data.metrics.unique_joined_applicants > data.metrics.unique_applicants ||
    data.metrics.unique_joined_applicants > data.metrics.joined ||
    Boolean(data.metrics.joined) !==
      Boolean(data.metrics.unique_joined_applicants) ||
    data.metrics.unique_applicants - data.metrics.unique_joined_applicants >
      data.metrics.applications - data.metrics.joined ||
    data.data_quality.applications_missing_status_history >
      data.metrics.applications ||
    data.metrics.joined > data.metrics.applications ||
    data.metrics.applications_last_30_days > data.metrics.applications
  ) {
    throw new Error("The analytics API returned inconsistent totals.");
  }
  const categories = data.category_months;
  const cutoff = utc(data.snapshot_at).slice(0, 7);
  if (
    !Array.isArray(categories) ||
    categories.some(
      (r) =>
        !r ||
        typeof r.label !== "string" ||
        !r.label.trim() ||
        typeof r.month !== "string" ||
        r.month > cutoff ||
        !/^\d{4}-(0[1-9]|1[0-2])$/.test(r.month) ||
        !Number.isSafeInteger(r.value) ||
        !Number.isSafeInteger(r.joined) ||
        r.joined < 0 ||
        r.joined > r.value,
    ) ||
    new Set(categories.map((r) => r.month + r.label)).size !==
      categories.length ||
    categories.reduce((n, r) => n + r.value, 0) !== data.metrics.applications ||
    categories.reduce((n, r) => n + r.joined, 0) !== data.metrics.joined
  )
    throw Error("Category totals do not reconcile");
  const chartFields = [
    "applications_by_status",
    "applications_by_month",
    "registrations_by_month",
    "applications_by_source",
    "jobs_by_status",
    "jobs_by_employment_type",
    "jobs_by_city",
    "jobs_by_category",
    "top_skills_in_demand",
  ];
  for (const field of chartFields) {
    if (
      !Array.isArray(data[field]) ||
      data[field].some(
        (row) =>
          !row ||
          typeof row.label !== "string" ||
          !row.label.trim() ||
          !Number.isSafeInteger(row.value) ||
          row.value < 0,
      )
    ) {
      throw new Error(`Analytics series "${field}" is missing or invalid.`);
    }
  }
  const m = data.metrics;
  const totalOf = (rows, key = "value") => rows.reduce((n, r) => n + r[key], 0);
  for (const field of [
    "applications_by_status",
    "applications_by_source",
    "jobs_by_status",
    "applications_by_month",
    "registrations_by_month",
  ]) {
    if (new Set(data[field].map((r) => r.label)).size !== data[field].length)
      throw Error("Duplicate analytics labels");
  }
  if (
    (data.jobs_by_status.find((r) => r.label === "published")?.value ?? 0) !==
      m.published_jobs ||
    totalOf(data.jobs_by_city) > m.published_jobs ||
    data.top_skills_in_demand.some((r) => r.value > m.published_jobs) ||
    data.registrations_by_month.some(
      (r) => r.value > m.registered_candidates,
    ) ||
    totalOf(data.applications_by_month) > m.applications
  )
    throw Error("Inconsistent job or activity counts");
  const stamp = new Date(data.snapshot_at);
  const monthly = new Map();
  for (let i = 0; i < 12; i++) {
    const date = new Date(
      Date.UTC(stamp.getUTCFullYear(), stamp.getUTCMonth() - i, 1),
    );
    const label = date.toLocaleDateString("en-US", {
      month: "short",
      year: "numeric",
      timeZone: "UTC",
    });
    monthly.set(
      label,
      totalOf(
        categories.filter((r) => r.month === date.toISOString().slice(0, 7)),
      ),
    );
  }
  for (const r of data.applications_by_month) {
    const label = r.label.replace("Sept ", "Sep ");
    if (monthly.get(label) !== r.value)
      throw Error("Monthly application mismatch");
    monthly.delete(label);
  }
  if ([...monthly.values()].some(Boolean))
    throw Error("Missing application month");
  const sources = data.applications_by_source;
  const sum = (key) => sources.reduce((total, r) => total + r[key], 0);
  for (const r of sources) {
    const keys = [
      "joined",
      "aged_applied",
      "recent",
      "recent_joined",
      "recent_aged_applied",
    ];
    if (
      keys.some((k) => !Number.isSafeInteger(r[k]) || r[k] < 0) ||
      r.recent > r.value ||
      r.recent_joined > r.joined ||
      r.recent_aged_applied > r.aged_applied ||
      r.recent_joined + r.recent_aged_applied > r.recent ||
      r.joined + r.aged_applied - r.recent_joined - r.recent_aged_applied >
        r.value - r.recent
    )
      throw Error("Inconsistent source counts");
  }
  if (
    sum("joined") !== data.metrics.joined ||
    sum("recent") !== data.metrics.applications_last_30_days ||
    sum("aged_applied") >
      data.applications_by_status
        .filter((r) => r.label === "applied")
        .reduce((v, r) => v + r.value, 0)
  )
    throw Error("Source totals do not reconcile");
  const statusesTotal = data.applications_by_status.reduce(
    (sum, row) => sum + row.value,
    0,
  );
  const joinedFromStatuses = data.applications_by_status
    .filter((row) => row.label === "joined")
    .reduce((sum, row) => sum + row.value, 0);
  const publishedJobsFromTypes = data.jobs_by_employment_type.reduce(
    (sum, row) => sum + row.value,
    0,
  );
  const allJobsFromStatuses = data.jobs_by_status.reduce(
    (sum, row) => sum + row.value,
    0,
  );
  const applicationsFromSources = data.applications_by_source.reduce(
    (sum, row) => sum + row.value,
    0,
  );
  const publishedJobsFromCategories = data.jobs_by_category.reduce(
    (sum, row) => sum + row.value,
    0,
  );
  const computedApplicationsPerJob = data.metrics.total_jobs
    ? data.metrics.applications / data.metrics.total_jobs
    : 0;
  if (statusesTotal !== data.metrics.applications) {
    throw new Error(
      "Application status chart does not match the application total.",
    );
  }
  if (joinedFromStatuses !== data.metrics.joined) {
    throw new Error(
      "Joined KPI does not match the joined application status count.",
    );
  }
  if (publishedJobsFromTypes !== data.metrics.published_jobs) {
    throw new Error(
      "Employment-type chart does not match the published jobs count.",
    );
  }
  if (
    allJobsFromStatuses !== data.metrics.total_jobs ||
    applicationsFromSources !== data.metrics.applications ||
    publishedJobsFromCategories !== data.metrics.published_jobs
  ) {
    throw new Error("A job or application breakdown does not match its total.");
  }
  if (
    Math.abs(computedApplicationsPerJob - data.metrics.applications_per_job) >
    0.0051
  ) {
    throw new Error(
      "Applications-per-job KPI does not match application and job totals.",
    );
  }
  if (
    !Array.isArray(data.top_jobs_by_applications) ||
    data.top_jobs_by_applications.length > Math.min(10, m.total_jobs) ||
    new Set(data.top_jobs_by_applications.map((row) => row?.reference)).size !==
      data.top_jobs_by_applications.length ||
    data.top_jobs_by_applications.some(
      (row) =>
        !row ||
        typeof row.reference !== "string" ||
        !row.reference.trim() ||
        !Number.isSafeInteger(row.positions) ||
        row.positions <= 0 ||
        typeof row.title !== "string" ||
        typeof row.city !== "string" ||
        typeof row.status !== "string" ||
        !Number.isSafeInteger(row.applications) ||
        row.applications < 0 ||
        !Number.isSafeInteger(row.joined) ||
        row.joined < 0 ||
        row.joined > row.applications,
    )
  ) {
    throw new Error("The top-jobs table is missing or invalid.");
  }
  const topApplications = totalOf(
    data.top_jobs_by_applications,
    "applications",
  );
  const topJoined = totalOf(data.top_jobs_by_applications, "joined");
  if (
    topJoined > m.joined ||
    topApplications - topJoined > m.applications - m.joined
  )
    throw Error("Top jobs exceed workspace totals");
  // Older APIs and roles without a complete job scope cannot support this measure.
  if (data.open_job_age != null) checkAge(data.open_job_age, data.metrics);
};

const previewVolumes = [
  120, 145, 176, 190, 205, 208, 225, 230, 245, 268, 320, 374,
];
const previewMonths = previewVolumes.map((_, index) =>
  new Date(Date.UTC(2026, index, 1)).toLocaleDateString("en-US", {
    month: "short",
    year: "numeric",
    timeZone: "UTC",
  }),
);
export const previewData = {
  scope: "tenant",
  open_job_age: {
    missing_date: 1,
    scheduled: 3,
    expired: 9,
    at_capacity: 10,
    over_capacity: 1,
    bands: [
      [0, 17, 6],
      [7, 47, 5],
      [30, 24, 3],
      [60, 9, 1],
      [90, 3, 1],
    ].map(([start_day, jobs, without_applications]) => ({
      start_day,
      jobs,
      without_applications,
    })),
  },
  tenant_id: "00000000-0000-4000-8000-000000000102",
  snapshot_at: new Date("2026-12-15T12:00:00Z").toISOString(),
  metrics: {
    registered_candidates: 1284,
    total_jobs: 186,
    published_jobs: 124,
    applications: 2706,
    unique_applicants: 1840,
    unique_joined_applicants: 65,
    joined: 68,
    applications_last_30_days: 374,
    applications_per_job: 14.55,
    median_days_to_join: 18.5,
  },
  category_months: previewVolumes.map((value, index) => ({
    month: "2026-" + String(index + 1).padStart(2, "0"),
    label: "Unclassified",
    value,
    joined: [5, 6, 6, 6, 7, 7, 7, 6, 7, 6, 4, 1][index],
  })),
  applications_by_status: [
    { label: "applied", value: 850 },
    { label: "screening", value: 520 },
    { label: "shortlisted", value: 410 },
    { label: "interview", value: 322 },
    { label: "offered", value: 246 },
    { label: "joined", value: 68 },
    { label: "rejected", value: 290 },
  ],
  applications_by_month: previewVolumes.map((value, index) => ({
    label: previewMonths[index],
    value,
  })),
  registrations_by_month: [
    65, 72, 83, 91, 94, 100, 106, 108, 115, 126, 150, 174,
  ].map((value, index) => ({ label: previewMonths[index], value })),
  jobs_by_employment_type: [
    { label: "Full Time", value: 62 },
    { label: "Contract", value: 32 },
    { label: "Internship", value: 18 },
    { label: "Part Time", value: 12 },
  ],
  jobs_by_status: [
    { label: "published", value: 124 },
    { label: "draft", value: 28 },
    { label: "paused", value: 16 },
    { label: "closed", value: 12 },
    { label: "filled", value: 6 },
  ],
  jobs_by_city: [
    { label: "Bengaluru", value: 32 },
    { label: "Mumbai", value: 24 },
    { label: "Hyderabad", value: 22 },
    { label: "Delhi", value: 18 },
    { label: "Chennai", value: 16 },
    { label: "Pune", value: 12 },
  ],
  jobs_by_category: [
    { label: "Campus Fresher", value: 44 },
    { label: "Professional Staffing", value: 31 },
    { label: "Managed Remote", value: 18 },
    { label: "General Staffing", value: 17 },
    { label: "Apprentice", value: 14 },
  ],
  applications_by_source: [
    {
      label: "Direct",
      value: 1280,
      joined: 21,
      aged_applied: 240,
      recent: 165,
      recent_joined: 2,
      recent_aged_applied: 65,
    },
    {
      label: "Campus",
      value: 604,
      joined: 15,
      aged_applied: 122,
      recent: 83,
      recent_joined: 3,
      recent_aged_applied: 34,
    },
    {
      label: "Referral",
      value: 438,
      joined: 22,
      aged_applied: 51,
      recent: 60,
      recent_joined: 4,
      recent_aged_applied: 13,
    },
    {
      label: "Recruiter",
      value: 245,
      joined: 7,
      aged_applied: 44,
      recent: 42,
      recent_joined: 2,
      recent_aged_applied: 12,
    },
    {
      label: "Consultant",
      value: 139,
      joined: 3,
      aged_applied: 21,
      recent: 24,
      recent_joined: 0,
      recent_aged_applied: 6,
    },
  ],
  top_skills_in_demand: [
    { label: "Python", value: 46 },
    { label: "SQL", value: 39 },
    { label: "Communication", value: 34 },
    { label: "React", value: 27 },
    { label: "PostgreSQL", value: 23 },
    { label: "Data Analysis", value: 19 },
  ],
  top_jobs_by_applications: [
    {
      reference: "ROLE-01",
      positions: 15,
      title: "Data Analyst · Graduate Programme",
      city: "Bengaluru",
      status: "published",
      applications: 452,
      joined: 12,
    },
    {
      reference: "ROLE-02",
      positions: 9,
      title: "Frontend Engineer",
      city: "Hyderabad",
      status: "published",
      applications: 380,
      joined: 9,
    },
    {
      reference: "ROLE-03",
      positions: 6,
      title: "Operations Associate",
      city: "Mumbai",
      status: "published",
      applications: 315,
      joined: 7,
    },
    {
      reference: "ROLE-04",
      positions: 5,
      title: "Product Support Specialist",
      city: "Pune",
      status: "closed",
      applications: 284,
      joined: 5,
    },
    {
      reference: "ROLE-05",
      positions: 7,
      title: "Junior Data Engineer",
      city: "Chennai",
      status: "published",
      applications: 261,
      joined: 4,
    },
  ],
  data_quality: { applications_missing_status_history: 0 },
};
