// View selection never grants a permission. Student is a candidate experience.
export const roles = [
  [
    "candidate",
    "Candidate",
    "Review applications and upcoming interviews.",
    "Other applications",
    ["Product analyst", "Screening"],
    ["UX researcher", "Applied"],
  ],
  [
    "student",
    "Student",
    "Track campus placements and your consent.",
    "Campus activity",
    ["Graduate programme", "Shortlisted"],
    ["Placement sharing", "Consent granted"],
  ],
  [
    "recruiter",
    "Recruiter",
    "Follow applications for your assigned jobs.",
    "Assigned jobs",
  ],
  [
    "gig_worker",
    "Gig worker",
    "Review shifts, schedule conflicts and provider earnings.",
    "My shifts",
  ],
  [
    "employer_admin",
    "Employer admin",
    "Review hiring across your organisation.",
    "Hiring capacity",
  ],
  [
    "placement_officer",
    "Placement officer",
    "Review campus activity shared with your institution.",
    "Placement drives",
    ["Engineering", "42 opted in"],
    ["Business operations", "19 opted in"],
  ],
  [
    "consultant",
    "Consultant",
    "Review accepted sourcing engagements.",
    "Engagements",
    ["Platform engineer", "Accepted"],
    ["Design lead", "Pending approval"],
  ],
  [
    "tenant_admin",
    "Workspace admin",
    "Check membership and workspace capacity.",
    "Membership",
  ],
  [
    "billing_admin",
    "Billing admin",
    "Reconcile collections, refunds and subscription seats.",
    "Subscription",
  ],
  [
    "platform_admin",
    "Platform admin",
    "Check runtime permissions and protected tables.",
    "Operations",
    ["Recovery drill", "Pending"],
    ["Evidence", "Review required"],
  ],
];
export const emailFor = (key) => key.replaceAll("_", "-") + "@talentra.test";
export const hiring = [
  "tenant_admin",
  "employer_admin",
  "recruiter",
  "placement_officer",
];

export const groups = [
  ["Find work", ["candidate", "student", "gig_worker"]],
  [
    "Hire & place",
    ["recruiter", "employer_admin", "consultant", "placement_officer"],
  ],
  [
    "Manage access & billing",
    ["tenant_admin", "billing_admin", "platform_admin"],
  ],
];

export const walkthroughs = {
  tenant_admin:
    "Assign sample seats and review coverage with the billing administrator.",
  billing_admin:
    "Simulate a partial refund and compare net collections across currencies.",
  candidate: "Withdraw an application and check the recruiter's queue.",
  recruiter: "Move an application forward and check the candidate's view.",
  gig_worker: "Apply for a shift and check for overlapping hours.",
  employer_admin: "Compare open places across jobs and assign a shift.",
  student: "Share an application with your college, then revoke access.",
  placement_officer: "See how student consent changes the placement report.",
};
