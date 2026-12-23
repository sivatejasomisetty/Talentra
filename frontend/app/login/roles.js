// View selection never grants a permission. Student is a candidate experience.
export const roles = [
  ["candidate","Candidate","Review applications and upcoming interviews.","Applications",["Frontend engineer","Interview"],["Product analyst","Screening"],["UX researcher","Applied"]],
  ["student","Student","Track campus placements and your consent.","Campus activity",["Graduate programme","Shortlisted"],["Placement sharing","Consent granted"]],
  ["recruiter","Recruiter","Follow applications for your assigned jobs.","Assigned jobs",["Frontend engineer","128 applications"],["Data analyst","86 applications"]],
  ["gig_worker","Gig worker","Check assignments and upcoming shifts.","My shifts",["Event support","Friday · 09:00–13:00"],["Inventory check","Saturday · 14:00–18:00"]],
  ["employer_admin","Employer admin","Review hiring across your organisation.","Hiring team",["Published jobs","12"],["Hiring teams","3"]],
  ["placement_officer","Placement officer","Review campus activity shared with your institution.","Placement drives",["Engineering","42 opted in"],["Business operations","19 opted in"]],
  ["consultant","Consultant","Review accepted sourcing engagements.","Engagements",["Platform engineer","Accepted"],["Design lead","Pending approval"]],
  ["tenant_admin","Workspace admin","Check membership and workspace capacity.","Membership",["Assigned seats","18 of 25"],["Invitations pending","3"]],
  ["billing_admin","Billing admin","Check subscription and payment status.","Subscription",["Team plan","Active"],["Latest invoice","Paid"]],
  ["platform_admin","Platform admin","Review operational checks and audit activity.","Operations",["Recovery drill","Pending"],["Evidence","Review required"]],
];
export const emailFor = key => key.replaceAll("_","-")+"@talentra.test";
export const hiring = ["tenant_admin","employer_admin","recruiter","placement_officer"];
