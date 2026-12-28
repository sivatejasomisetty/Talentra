// Execute the API's aggregate against inline relations. Assignment flags stand
// in for membership. Actual grants and RLS need the separate QA database.
const assert = require("node:assert/strict");
const { execFileSync } = require("node:child_process");
const path = require("node:path");
const { PGlite } = require("@electric-sql/pglite");

const query = execFileSync(
  process.argv[2] || "python",
  ["-c", "from app.api.v1.analytics import PROGRESSION; print(PROGRESSION)"],
  { cwd: path.resolve(__dirname, ".."), encoding: "utf8" },
);

const fixtures = `
WITH job_fixture AS (
  SELECT id,tenant_id,assigned,'job_status.'||status AS job_status_key,
    now()-age_h*interval '1 hour' AS published_at,
    CASE WHEN deleted THEN now() END AS deleted_at
  FROM (VALUES
    (1,1,true,'closed',210,false), (2,1,true,'published',240,false),
    (3,1,true,'draft',230,false), (4,1,false,'published',220,false),
    (5,1,true,'published',220,true), (6,2,true,'published',200,false),
    (7,1,true,'published',241,false), (8,1,true,'published',-1,false),
    (9,4,true,'published',168,false), (10,4,true,'published',167,false),
    (11,4,true,'closed',720,false), (12,4,true,'closed',1440,false)
  ) j(id,tenant_id,assigned,status,age_h,deleted)
), app_fixture AS (
  SELECT id,tenant_id,job_requirement_id,'application_status.'||status AS application_status_key,
    now()-age_h*interval '1 hour' AS submitted_at
  FROM (VALUES
    (1,1,1,'joined',200), (2,1,1,'offered',200), (3,1,1,'joined',200),
    (4,1,1,'applied',168), (5,1,1,'applied',220), (6,1,1,'applied',10),
    (7,1,1,'joined',7), (8,1,1,'withdrawn',3), (9,1,3,'applied',9),
    (10,1,7,'applied',9), (11,1,1,'applied',-1), (12,1,1,'applied',241),
    (13,1,4,'applied',1), (14,1,5,'applied',1), (15,2,6,'applied',1),
    (16,4,9,'joined',168), (17,4,10,'joined',166),
    (18,4,11,'joined',721), (19,4,11,'joined',384), (20,4,12,'joined',1100)
  ) a(id,tenant_id,job_requirement_id,status,age_h)
), event_fixture AS (
  SELECT e.id,application_id,submitted_at+delay_h*interval '1 hour' AS changed_at,
    'application_status.'||prior AS previous_status_key,
    'application_status.'||stage AS new_status_key
  FROM (VALUES
    (0,1,0,null,'applied'), (1,1,2,'applied','screening'), (2,1,2,'screening','shortlisted'),
    (3,1,2,'shortlisted','interview'), (4,1,2,'interview','offered'),
    (5,1,2,'offered','joined'),
    -- Reverse order at one timestamp must not match.
    (6,2,0,null,'shortlisted'), (7,2,4,'shortlisted','joined'), (8,2,4,'joined','offered'),
    -- A later valid pair counts once despite an earlier join and repeat offers.
    (9,3,0,null,'applied'), (10,3,6,'applied','joined'), (11,3,8,'joined','offered'),
    (12,3,9,'offered','joined'), (13,3,10,'joined','offered'), (14,3,11,'offered','joined'),
    (15,4,0,null,'applied'), (16,4,4,'applied','applied'), (17,5,0,null,'applied'),
    (18,6,-1,null,'applied'), (19,6,11,'applied','joined'),
    (20,7,0,null,'joined'), (21,8,0,null,'applied'), (22,8,1,'applied','withdrawn'),
    (23,16,168,'offered','joined'), (24,17,1,'offered','joined'),
    (25,18,3,'offered','joined'), (26,19,-1,'offered','joined'),
    (27,19,385,'offered','joined'), (28,20,380,'offered','joined')
  ) e(id,application_id,delay_h,prior,stage)
  JOIN app_fixture a ON a.id=application_id
), jobs AS (`;
assert.match(query, /^\s*WITH jobs AS \(/);
const sql = query
  .replace("WITH jobs AS (", fixtures)
  .replace("recruitment.job_requirement", "job_fixture")
  .replace("recruitment.application_status_event", "event_fixture")
  .replace("recruitment.application", "app_fixture")
  .replace("security.is_assigned_job_member(j.id,j.tenant_id)", "j.assigned")
  .replaceAll(":tenant_id", "$1::int")
  .replaceAll(":assigned_only", "$2::boolean")
  .replaceAll(":days", "$3::int");

async function main() {
  const db = new PGlite();
  try {
    await db.exec("BEGIN READ ONLY");
    const check = async (params, expected) => {
      const { rows } = await db.query(sql, params);
      assert.equal(rows.length, 1);
      for (const [key, value] of Object.entries(expected))
        assert.deepEqual(rows[0][key], value, key);
    };
    const milestones = (...points) =>
      [7, 14, 30, 60].map((day, i) => {
        const [eligible, applied, joined] = points[i] || [0, 0, 0];
        return { day, eligible, applied, joined };
      });
    await check([1, true, 10], {
      submitted: 10,
      missing: 3,
      reached_shortlisted: 2,
      screen_to_shortlist: 1,
      shortlist_to_interview: 1,
      interview_to_offer: 1,
      offer_to_join: 2,
      reached_joined: 4,
      current_joined: 3,
      reached_offered: 3,
      changed: 4,
      median_hours: 3,
      waiting: 2,
      overdue: 1,
      oldest_hours: 220,
      posted_jobs: 2,
      post_applications: 7,
      jobs_with_applications: 1,
      speed: {
        median_application_hours: 10,
        median_join_hours: 12,
        joined_jobs: 1,
        milestones: milestones([2, 1, 1]),
      },
    });
    await check([1, false, 10], {
      submitted: 11,
      posted_jobs: 3,
      post_applications: 8,
      jobs_with_applications: 2,
      speed: {
        median_application_hours: 114.5,
        median_join_hours: 12,
        joined_jobs: 1,
        milestones: milestones([3, 1, 1]),
      },
    });
    await check([2, true, 10], {
      submitted: 1,
      missing: 1,
      changed: 0,
      waiting: 0,
      oldest_hours: null,
      median_hours: null,
    });
    await check([3, true, 10], {
      submitted: 0,
      posted_jobs: 0,
      speed: {
        median_application_hours: null,
        median_join_hours: null,
        joined_jobs: 0,
        milestones: milestones(),
      },
      post_applications: 0,
      changed: 0,
      median_hours: null,
    });
    // The 167-hour-old job already has a join but cannot contribute to day 7.
    // The job with only pre-submission and future events has no qualifying join.
    await check([4, true, 90], {
      posted_jobs: 4,
      post_applications: 4,
      jobs_with_applications: 4,
      speed: {
        median_application_hours: 168.5,
        median_join_hours: 168,
        joined_jobs: 3,
        milestones: milestones([3, 1, 1], [2, 1, 0], [2, 2, 1], [1, 1, 1]),
      },
    });
    await db.exec("ROLLBACK");
    console.log("Progression SQL passed 5 read-only inline cohorts in PGlite.");
  } finally {
    await db.close();
  }
}
main().catch((err) => {
  console.error(err.message);
  process.exitCode = 1;
});
