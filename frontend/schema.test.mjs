import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { shortestPath } from "./app/studio/paths.mjs";

const { tables, links, rls, views } = JSON.parse(
  readFileSync(new URL("./app/studio/map.json", import.meta.url)),
);

test("The campus job key retains tenant ownership after the original key is dropped", () => {
  const matches = links.filter(
    ([a, b]) =>
      a === "campus.placement_drive" && b === "recruitment.job_requirement",
  );
  assert.equal(matches.length, 1);
  assert.deepEqual(matches[0].slice(3), [
    ["job_requirement_id", "job_owner_tenant_id"],
    ["id", "tenant_id"],
  ]);
  assert.ok(links.some((link) => link[2] === "fk_placement_drive_created_by"));
  assert.equal(rls["campus.placement_drive"], "enabled");
  assert.equal(rls["profile.candidate_education"], "enabled");
  assert.equal(rls["security.audit_event"], "forced");
  assert.ok(views.includes("analytics.agg_job_source_day"));
  assert.ok(
    tables["profile.candidate_contact"].some(
      ([name, , nullable]) => name === "row_version" && !nullable,
    ),
  );
});

test("Paths preserve declared direction, traverse cycles, and separate isolated tables", () => {
  const a = "profile.candidate_profile",
    b = "recruitment.application_visibility_grant";
  const path = shortestPath(links, a, b);
  assert.equal(path.length, 2);
  assert.deepEqual(path[0].slice(0, 2), ["recruitment.application", a]);
  assert.deepEqual(path[1].slice(0, 2), [b, "recruitment.application"]);
  assert.deepEqual(shortestPath(links, a, a), []);
  assert.equal(shortestPath(links, a, "support.faq_article"), null);
  for (const [child, parent, , local, remote] of links) {
    assert.ok(local.length > 0 && local.length === remote.length);
    for (const [table, cols] of [
      [child, local],
      [parent, remote],
    ]) {
      for (const key of cols)
        assert.ok(tables[table].some(([field]) => field === key));
    }
  }
});
