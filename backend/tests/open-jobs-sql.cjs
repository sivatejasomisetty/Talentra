// Run the API query against read-only inline rows. These booleans stand in for
// role and assignment functions. This checks the query, not PostgreSQL grants.
const assert = require("node:assert/strict");
const { execFileSync } = require("node:child_process");
const path = require("node:path");
const { PGlite } = require("@electric-sql/pglite");

const [query, guard, topJobs] = JSON.parse(
  execFileSync(
    process.argv[2] || "python",
    [
      "-c",
      "import json; from app.api.v1.analytics import OVERVIEW_TOTALS, REPORT_ACCESS, TOP_JOBS; print(json.dumps([str(OVERVIEW_TOTALS), str(REPORT_ACCESS), str(TOP_JOBS)]))",
    ],
    { cwd: path.resolve(__dirname, ".."), encoding: "utf8" },
  ),
);
const accessSql = guard
  .replaceAll(":role", "$1")
  .replaceAll(
    "security.has_tenant_role(:tenant_id, 'recruiter')",
    "$2::boolean",
  )
  .replaceAll(
    "security.has_tenant_role(:tenant_id, 'employer_admin')",
    "$3::boolean",
  )
  .replaceAll(
    "security.has_tenant_role(:tenant_id, 'tenant_admin')",
    "$4::boolean",
  );
const fixtures = `
WITH job_fixture AS (
  SELECT id, tenant_id, assigned, 'job_status.'||status AS job_status_key,
         'JOB-'||lpad(id::text,2,'0') AS public_id, 'Engineer' AS title, ' ' AS city_name,
         now()-age_h*interval '1 hour' AS published_at,
         now()+remaining_h*interval '1 hour' AS application_deadline,
         positions_available, CASE WHEN deleted THEN now() END AS deleted_at
  FROM (VALUES
   (1,1,true,'published',0,1,1,false),(2,1,true,'published',168,0,1,false),
   (3,1,true,'published',169,null,2,false),(4,1,true,'published',720,5,1,false),
   (5,1,true,'published',721,1,2,false),(6,1,true,'published',1440,0,1,false),
   (7,1,true,'published',2160,null,1,false),(8,1,true,'published',2161,1,1,false),
   (9,1,true,'published',null,null,1,false),(10,1,true,'published',-1,null,1,false),
   (11,1,true,'published',730,-1,1,false),(12,1,true,'published',740,5,1,false),
   (13,1,true,'published',750,5,1,false),(14,1,true,'published',800,5,1,true),
   (15,1,true,'draft',800,5,1,false),(16,1,true,'closed',800,5,1,false),
   (17,1,false,'published',840,null,1,false),(18,2,true,'published',850,null,1,false)
  ) j(id,tenant_id,assigned,status,age_h,remaining_h,positions_available,deleted)
), app_fixture AS (
  SELECT row_number() OVER () AS id, tenant_id, job_requirement_id, candidate_profile_id,
         now()-age_h*interval '1 hour' AS submitted_at, 'application_status.'||status AS application_status_key
  FROM (VALUES
    (1,2,1,168,'withdrawn'),(1,3,2,1,'joined'),(1,4,2,720,'applied'),
    (1,5,3,730,'joined'),(1,6,3,-1,'applied'),(1,7,3,10,'rejected'),
    (1,11,5,3,'joined'),(1,12,6,3,'joined'),(1,13,7,2,'joined'),(1,13,8,1,'joined'),
    (1,14,9,3,'joined'),(1,16,1,4,'applied'),(1,17,10,1,'applied'),(2,18,12,0,'applied')
  ) a(tenant_id,job_requirement_id,candidate_profile_id,age_h,status)
), visible_jobs AS (`;
const sql = query
  .replace("WITH visible_jobs AS (", fixtures)
  .replace("recruitment.job_requirement", "job_fixture")
  .replace("recruitment.application", "app_fixture")
  .replace("security.is_assigned_job_member(j.id, j.tenant_id)", "j.assigned")
  .replaceAll(
    /security\.has_tenant_role\(:tenant_id, '(tenant_admin|employer_admin)'\)/g,
    "$3::boolean",
  )
  .replaceAll(":tenant_id", "$1::int")
  .replaceAll(":assigned_only", "$2::boolean");

async function main() {
  const { checkAge } = await import("../../frontend/app/job-age.mjs");
  const db = new PGlite();
  try {
    await db.exec("BEGIN READ ONLY");
    const postings =
      fixtures.split(", visible_jobs AS (")[0] +
      topJobs
        .replace("recruitment.job_requirement", "job_fixture")
        .replace("recruitment.application", "app_fixture")
        .replace(
          "security.is_assigned_job_member(j.id, j.tenant_id)",
          "j.assigned",
        )
        .replaceAll(":tenant_id", "$1::int")
        .replaceAll(":assigned_only", "$2::boolean");
    const list = async (tenant, assigned) =>
      (await db.query(postings, [tenant, assigned])).rows;
    const scoped = await list(1, true);
    assert.equal(scoped.length, 10);
    assert.deepEqual(scoped[0], {
      reference: "JOB-13",
      title: "Engineer",
      city: "Location not specified",
      status: "published",
      applications: 2,
      joined: 2,
      positions: 1,
    });
    assert.deepEqual(
      scoped.map((job) => job.reference),
      [13, 2, 3, 4, 5, 7, 11, 12, 16, 1].map(
        (id) => "JOB-" + String(id).padStart(2, "0"),
      ),
    );
    assert.equal(scoped.at(-1).applications, 0);
    assert.equal((await list(1, false)).at(-1).reference, "JOB-17");
    assert.deepEqual(
      (await list(2, true)).map((job) => job.reference),
      ["JOB-18"],
    );
    assert.deepEqual(await list(3, false), []);
    console.log(
      "Top postings reconcile under four inline scopes, including excess joins and tied titles.",
    );
    const roles = ["recruiter", "employer_admin", "tenant_admin"];
    for (let mask = 0; mask < 8; mask++) {
      const flags = roles.map((_, i) => Boolean(mask & (1 << i)));
      const active = roles.filter((_, i) => flags[i]);
      for (const role of [null, ...roles, "placement_officer", "unknown"]) {
        const expected =
          role === null
            ? (active[0] ?? null)
            : active.includes(role)
              ? role
              : null;
        const { rows } = await db.query(accessSql, [role, ...flags]);
        assert.deepEqual(Object.values(rows[0]), [expected]);
      }
    }
    console.log("48 role and grant combinations passed.");
    async function report(...params) {
      const {
        rows: [record],
      } = await db.query(sql, params);
      if (record.open_job_age) checkAge(record.open_job_age, record);
      return record;
    }
    const assigned = await report(1, true, false);
    const { snapshot_at, open_job_age, ...totals } = assigned;
    assert.ok(snapshot_at);
    assert.deepEqual(totals, {
      total_jobs: 15,
      published_jobs: 13,
      applications: 10,
      unique_applicants: 7,
      unique_joined_applicants: 6,
      joined: 6,
      applications_last_30_days: 9,
    });
    assert.deepEqual(open_job_age, {
      missing_date: 1,
      scheduled: 1,
      expired: 1,
      at_capacity: 1,
      over_capacity: 1,
      bands: [
        [0, 2, 1],
        [7, 2, 0],
        [30, 2, 2],
        [60, 1, 0],
        [90, 1, 1],
      ].map(([start_day, jobs, without_applications]) => ({
        start_day,
        jobs,
        without_applications,
      })),
    });
    const all = await report(1, false, true);
    assert.equal(all.total_jobs, 16);
    assert.deepEqual(all.open_job_age.bands[2], {
      start_day: 30,
      jobs: 3,
      without_applications: 2,
    });
    assert.equal((await report(1, false, false)).open_job_age, null);
    assert.equal((await report(2, true, false)).open_job_age.bands[2].jobs, 1);
    const empty = await report(3, true, false);
    assert.equal(empty.total_jobs, 0);
    assert.ok(empty.open_job_age.bands.every((b) => b.jobs === 0));
    console.log(
      "Open job ages and overview totals passed 5 inline SQL scopes.",
    );
  } finally {
    await db.close();
  }
}
main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
