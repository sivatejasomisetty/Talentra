import { validateCampus } from "../campus-data.mjs";

// A single simulated student can change visibility. This example has no
// identity, API requests, browser storage or link to an authenticated session.
const records = [
  ["a", "engineering", "joined"],
  ["a", "operations", "withdrawn"],
  ["b", "engineering", "offered"],
  ["c", "operations", "interview"],
  ["c", "consulting", "shortlisted"],
  ["d", "consulting", "joined"],
  ["e", "engineering", "interview"],
  ["f", "operations", "applied"],
];
export function placementSample(sharing) {
  const visible = sharing
    ? [...records, ["student", "engineering", "joined"]]
    : records;
  const stages = {};
  for (const [, , stage] of visible) stages[stage] = (stages[stage] ?? 0) + 1;
  const data = {
    tenant_name: "Aarohan Institute · Simulated cohort",
    snapshot_at: "2026-12-22T10:00:00Z",
    applications: visible.length,
    students: new Set(visible.map((r) => r[0])).size,
    employers: new Set(visible.map((r) => r[1])).size,
    joined_students: new Set(
      visible.filter((r) => r[2] === "joined").map((r) => r[0]),
    ).size,
    stages,
    drives: [
      {
        id: "1",
        drive_code: "ENG-27",
        title: "Graduate engineering",
        drive_status: "open",
        registration_start: "2026-12-18T04:30:00Z",
        registration_end: "2026-12-28T11:30:00Z",
        drive_date: "2027-01-08T04:30:00Z",
        min_cgpa: 7,
        max_active_backlogs: 0,
        assessed: 68,
        eligible: 13,
        opted_in: 42,
        placed: 0,
        opted_out: 5,
        ineligible: 8,
      },
      {
        id: "2",
        drive_code: "OPS-26",
        title: "Business operations",
        drive_status: "completed",
        registration_start: "2026-11-10T04:30:00Z",
        registration_end: "2026-11-20T11:30:00Z",
        drive_date: "2026-11-25T04:30:00Z",
        min_cgpa: 6.5,
        max_active_backlogs: 1,
        assessed: 37,
        eligible: 0,
        opted_in: 19,
        placed: 6,
        opted_out: 4,
        ineligible: 8,
      },
    ],
  };
  validateCampus(data);
  return data;
}
