import assert from "node:assert/strict";
import test from "node:test";
import { previewData, validateOverview } from "./app/data.js";

test("The selected grant must match the response for the same tenant", () => {
  const body = structuredClone(previewData);
  assert.throws(() => validateOverview(body, "employer_admin"), /report role/);
  body.report_role = "tenant_admin";
  validateOverview(body, "tenant_admin");
  for (const role of ["recruiter", "employer_admin"]) {
    assert.throws(() => validateOverview(body, role), /report role/);
  }
});

test("Recruiters cannot receive tenant affiliation totals or trends", () => {
  const body = structuredClone(previewData);
  body.report_role = "recruiter";
  const check = () => validateOverview(body, "recruiter");
  assert.throws(check, /affiliation data/);
  body.metrics.registered_candidates = null;
  assert.throws(check, /affiliation data/);
  body.registrations_by_month = [];
  check();
  body.metrics.registered_candidates = 0;
  assert.throws(check, /affiliation data/);
});
