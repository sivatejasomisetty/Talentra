// Launch Next in API mode on loopback. All identity and API traffic is intercepted.
const { chromium } = require("playwright");
const assert = require("node:assert/strict");
const { randomUUID, generateKeyPairSync, sign } = require("node:crypto");
const { privateKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
function identity(nonce) {
  const now = Math.floor(Date.now() / 1000);
  const payload = [
    { alg: "RS256", typ: "JWT" },
    {
      iss: issuer,
      sub: "fixture",
      aud: "fixture",
      iat: now,
      exp: now + 600,
      nonce,
    },
  ]
    .map((v) => Buffer.from(JSON.stringify(v)).toString("base64url"))
    .join(".");
  return (
    payload +
    "." +
    sign("sha256", Buffer.from(payload), privateKey).toString("base64url")
  );
}
const port = Number(process.env.TALENTRA_TEST_PORT || 3184);
assert.ok(Number.isInteger(port) && port > 0 && port <= 65535);
const origin = "http://127.0.0.1:" + port,
  issuer = "https://issuer.invalid";
(async () => {
  const { previewData, validateOverview } =
    await import("../../frontend/app/data.js");
  validateOverview(previewData);
  const b = await chromium.launch({ channel: "chrome" });
  try {
    const p = await b.newPage({ viewport: { width: 390, height: 890 } });
    p.setDefaultTimeout(15000);
    const errors = [];
    const violations = [];
    const inspect = await require("./scan-page.cjs")(p, violations);
    let progressionRequests = 0,
      blockHistory = false,
      corruptHistory = false;
    const exports = [];
    p.on("download", (file) => exports.push(file.suggestedFilename()));
    p.on("pageerror", (e) => errors.push(e.name));
    p.on("dialog", (d) => d.accept());
    const tenant = previewData.tenant_id,
      member = randomUUID();
    const university = randomUUID(),
      grant = randomUUID(),
      grantedAt = "2026-12-10T18:10:30.123456Z";
    let shared = false;
    const choiceA = randomUUID(),
      choiceB = randomUUID();
    const questions = [
      "text",
      "boolean",
      "single_choice",
      "multiple_choice",
    ].map((type, i) => ({
      id: randomUUID(),
      type,
      prompt: ["Your experience", "Remote work", "Preferred shift", "Tools"][i],
      required: true,
      options:
        i === 2
          ? [
              { id: choiceA, label: "Morning" },
              { id: randomUUID(), label: "Evening" },
            ]
          : i === 3
            ? [
                { id: choiceB, label: "PostgreSQL" },
                { id: randomUUID(), label: "Python" },
              ]
            : [],
    }));
    const job = {
      id: randomUUID(),
      title: "Data engineer",
      description: "Build batch workflows",
      positions_available: 1,
      stage: "published",
    };
    const shift = {
      id: randomUUID(),
      title: "Design workshop",
      category: "design",
      description: "Deliver the workshop",
      start_at: "2034-04-01T08:00:00Z",
      end_at: "2034-04-01T12:00:00Z",
      capacity: 1,
      accepted_count: 0,
      price: "125.40",
      currency_code: "INR",
      basis: "hourly",
      pending: 0,
      available: true,
      status: "open",
    };
    const application = {
      id: randomUUID(),
      public_name: "Worker A",
      applied_at: previewData.snapshot_at,
      status: "applied",
    };
    const rejectId = randomUUID(),
      withdrawId = randomUUID();
    let rejected = false,
      withdrawn = false,
      cancelState = "assigned",
      invalidTotals = false;
    const invitation = {
      id: randomUUID(),
      brief: "Find two designers",
      target_count: 2,
      active: true,
      status: "invited",
    };
    let accepted = false,
      conflict = true,
      posted = false;
    const record = {
      id: randomUUID(),
      stage: "applied",
      title: job.title,
      row_version: 1,
      submitted_at: previewData.snapshot_at,
    };
    let phone = null,
      phoneWrites = 0;
    let corruptQueue = false;
    let expectedReportRole,
      holdOverview,
      teammateReviewed = false,
      overviewRequests = 0,
      movedFamily = false,
      wrongRole = false,
      interruptOverview = false,
      missingAssignment = false;
    let directoryCalls = 0,
      deniedDirectory = false,
      revokeAccess = false;
    const otherTenant = randomUUID();
    let responses,
      published = false,
      sent = false,
      denied = false,
      nonce;
    await p.route("**/*", async (route) => {
      const req = route.request(),
        u = new URL(req.url());
      const send = (json, status = 200) =>
        route.fulfill({
          json,
          status,
          headers: { "access-control-allow-origin": origin },
        });
      if (u.origin === issuer) {
        console.log("Fixture identity path", u.pathname);
        if (u.pathname.includes("well-known"))
          return send({
            issuer,
            authorization_endpoint: issuer + "/auth",
            token_endpoint: issuer + "/token",
          });
        if (u.pathname === "/auth") {
          nonce = u.searchParams.get("nonce") || undefined;
          const callback = new URL("/", origin);
          callback.hash = new URLSearchParams({
            code: randomUUID(),
            state: u.searchParams.get("state"),
          }).toString();
          return route.fulfill({
            status: 302,
            headers: { location: callback.href },
          });
        }
        if (u.pathname === "/token")
          return send({
            id_token: identity(nonce),
            access_token: randomUUID(),
            token_type: "Bearer",
            expires_in: 3600,
            scope: "openid",
          });
        return route.abort();
      }
      if (u.origin !== origin) return route.abort();
      if (u.pathname === "/auth/browser")
        return send({
          authority: issuer,
          client_id: "fixture",
          audience: "test",
        });
      if (!u.pathname.startsWith("/api/")) return route.continue();
      if (!req.headers().authorization) return send({}, 401);
      if (u.pathname === "/api/v1/me/workspaces") {
        assert.equal(req.headers()["x-tenant-id"], undefined);
        directoryCalls++;
        const role = u.searchParams.get("role");
        const only = { id: tenant, tenant_name: "Nila Analytics" };
        if (deniedDirectory) return send({}, 503);
        if (role === "consultant")
          return send({ available: false, workspaces: [] });
        if (role === "tenant_admin")
          return send({
            available: true,
            workspaces: [
              only,
              { id: otherTenant, tenant_name: "Other division" },
            ],
          });
        if (role === "billing_admin" || role === "recruiter")
          return send({ available: true, workspaces: [only] });
        return send({ available: true, workspaces: [] });
      }
      if (u.pathname === "/api/v1/campus/me") {
        assert.equal(req.headers()["x-tenant-id"], undefined);
        return send([
          {
            university_id: university,
            university_name: "Aarohan Institute",
            affiliated: true,
            grant_id: shared ? grant : null,
            granted_at: shared ? grantedAt : null,
            consent_active: shared,
            expires_at: shared ? "2027-01-09T18:10:30Z" : null,
            shared_applications: shared ? 1 : 0,
          },
        ]);
      }
      if (u.pathname === "/api/v1/campus/share/" + record.id) {
        assert.equal(req.headers()["x-tenant-id"], university);
        assert.equal(req.method(), "POST");
        assert.deepEqual(req.postDataJSON(), {
          grant_id: null,
          granted_at: null,
          days: 30,
        });
        shared = true;
        return send({ expires_at: "2027-01-09T18:10:30Z" });
      }
      if (u.pathname === "/api/v1/campus/revoke/" + grant) {
        assert.equal(req.headers()["x-tenant-id"], university);
        assert.equal(req.method(), "POST");
        assert.deepEqual(req.postDataJSON(), { granted_at: grantedAt });
        shared = false;
        return send({ applications_revoked: 1 });
      }
      if (u.pathname === "/api/v1/candidates/me/phone") {
        assert.equal(req.headers()["x-tenant-id"], undefined);
        assert.equal(u.search, "");
        if (req.method() === "GET")
          return send({
            available: true,
            phone,
            countries: [
              { code: "IN", name: "India" },
              { code: "US", name: "United States" },
            ],
          });
        const edit = req.postDataJSON();
        phoneWrites++;
        if (edit.action === "remove") {
          assert.deepEqual(edit, {
            action: "remove",
            contact_id: phone.contact_id,
            row_version: phone.row_version,
          });
          phone = null;
          return send({ status: "removed" });
        }
        assert.equal(edit.action, "save");
        if (phone) {
          assert.equal(edit.row_version, phone.row_version);
          assert.equal(edit.contact_id, phone.contact_id);
          phone.row_version++;
          return send({}, 409);
        }
        assert.deepEqual(edit, {
          action: "save",
          number: "+919999000456",
          country: "IN",
        });
        phone = {
          ending: "0456",
          contact_id: randomUUID(),
          row_version: 1,
          country: "IN",
          verified: false,
          private: true,
        };
        return send({ status: "added" });
      }
      if (u.pathname === "/api/v1/candidates/me") {
        assert.equal(req.headers()["x-tenant-id"], undefined);
        return send({
          full_name: "Demo Candidate",
          headline: "Engineer",
          summary: "",
        });
      }
      if (u.pathname === "/api/v1/platform/checks") {
        assert.equal(req.headers()["x-tenant-id"], undefined);
        return send({
          as_of: previewData.snapshot_at,
          restricted: true,
          read_only: true,
          consistent: true,
          ordinary_access: true,
          tables: [
            {
              relation: "security.audit_event",
              present: true,
              rls_active: true,
              independent_owner: true,
              protected_history: false,
            },
            {
              relation: "billing.wallet",
              present: true,
              rls_active: true,
              independent_owner: true,
              protected_history: null,
            },
          ],
        });
      }
      if (req.headers()["x-tenant-id"] !== tenant) return send({}, 403);
      const path = u.pathname.slice("/api/v1".length);
      if (path === "/billing")
        return send({
          as_of: previewData.snapshot_at,
          collections: [
            {
              currency_code: "INR",
              gross: "7500.00",
              refunded: "0",
              conflicts: 0,
            },
            {
              currency_code: "USD",
              gross: "1200.00",
              refunded: "1200.01",
              conflicts: 1,
            },
          ],
          wallets: [
            {
              currency_code: "INR",
              balance: "10000.00",
              status: "active",
              ledger_total: "9999.99",
              entries: 2,
              reconciled: false,
            },
          ],
          activity: [
            {
              kind: "Payment orders",
              currency_code: "INR",
              status: "succeeded",
              records: 1,
              total: "7500.00",
            },
            {
              kind: "Payment orders",
              currency_code: "USD",
              status: "succeeded",
              records: 1,
              total: "1200.00",
            },
            {
              currency_code: "INR",
              kind: "Invoices",
              status: "overdue",
              records: 2,
              total: "3849.23",
            },
            {
              currency_code: "USD",
              kind: "Refunds",
              status: "processed",
              records: 1,
              total: "1200.01",
            },
          ],
          licences: [
            {
              id: member,
              plan_name: "Team licence",
              maximum_users: 10,
              occupied: 10,
              status: "active",
              period_end: null,
              maximum_devices_per_user: 2,
            },
          ],
        });
      if (path === "/employer/gigs/outcomes" || path === "/gigs/outcomes") {
        const days = Number(u.searchParams.get("days"));
        const accepted =
          days === 10 ? 0 : path.startsWith("/employer/") ? 4 : 2;
        return send([
          {
            days,
            as_of: previewData.snapshot_at,
            applications: accepted * 2,
            accepted,
            pending: accepted,
            withdrawn: 0,
            rejected: 0,
            conflicts: Number(days === 365),
            cancelled: Number(accepted > 0),
            due: days === 10 ? 0 : 6,
            completed: days === 10 ? 0 : 3,
            due_cancelled: days === 10 ? 0 : 1,
            overdue: days === 10 ? 0 : 2,
            provider_completed: days === 10 ? 0 : days === 30 ? 4 : 2,
            ...(path.startsWith("/employer/")
              ? {
                  workers: days === 10 ? 0 : 2,
                  repeat_workers: days === 10 ? 0 : 1,
                  fill_times:
                    days === 10
                      ? {}
                      : {
                          single: {
                            requests: 2,
                            started: 1,
                            filled: 1,
                            first_hours: 0,
                            full_hours: 0,
                            conflicts: 0,
                          },
                          multiple: {
                            requests: 2,
                            started: 2,
                            filled: 1,
                            first_hours: 36,
                            full_hours: 120,
                            conflicts: 0,
                          },
                        },
                }
              : {}),
          },
        ]);
      }
      if (path === "/employer/gigs") {
        if (req.method() === "POST") {
          const payload = req.postDataJSON();
          assert.equal(payload.capacity, 1);
          assert.equal(payload.organisation_id, member);
          assert.equal(payload.amount, "125.40");
          assert.ok(payload.end_at.endsWith("Z"));
          posted = true;
          return send({ id: shift.id }, 201);
        }
        return send({
          organisations: [{ id: member, display_name: "Example" }],
          capacity: {
            shifts: posted ? 1 : 0,
            places: posted ? 1 : 0,
            reserved: shift.accepted_count,
          },
          requests: posted ? [shift] : [],
        });
      }
      const queue = "/employer/gigs/" + shift.id + "/applications";
      if (path === queue)
        return send([
          ...(accepted
            ? []
            : [{ ...application, can_reject: true, can_accept: true }]),
          ...(rejected
            ? []
            : [
                {
                  ...application,
                  id: rejectId,
                  public_name: "Worker B",
                  can_accept: !accepted,
                  can_reject: true,
                },
              ]),
        ]);
      if (path === queue + "/" + rejectId + "/reject") {
        rejected = true;
        shift.pending--;
        return send({ status: "rejected" });
      }
      if (path === queue + "/" + application.id + "/accept") {
        if (conflict) return send({}, 409);
        accepted = true;
        Object.assign(shift, {
          accepted_count: 1,
          pending: 1,
          review_filled: true,
          available: false,
          status: "filled",
        });
        return send({ assignment_id: randomUUID() });
      }
      if (path === "/gigs")
        return send([
          { ...shift, id: member, overlaps: true },
          ...(shift.pending ? [] : [shift]),
        ]);
      if (path === "/gigs/" + shift.id + "/applications") {
        assert.equal(req.postDataJSON().cover_note, "Available");
        shift.pending = 2;
        return send({ id: application.id }, 201);
      }
      if (path === "/gigs/applications/" + withdrawId + "/withdraw") {
        withdrawn = true;
        return send({ status: "withdrawn" });
      }
      if (path === "/gigs/applications/" + application.id + "/cancel") {
        cancelState = "cancellation_pending";
        return send({ status: cancelState });
      }
      if (path === "/gigs/earnings") {
        const amounts = {
          latest: previewData.snapshot_at,
          snapshots: 2,
          estimated: "125.40",
          estimated_count: 1,
          projected: null,
          projected_count: 0,
          total: "0.00",
          total_count: 1,
        };
        return send([
          { ...amounts, currency_code: "INR" },
          {
            ...amounts,
            currency_code: "USD",
            total: "12345678901234567.89",
            total_count: invalidTotals ? 3 : 2,
          },
        ]);
      }
      if (path === "/gigs/mine")
        return send([
          {
            ...application,
            ...(accepted
              ? {
                  assignment:
                    cancelState === "cancelled" ? "cancelled" : "assigned",
                  worker_action:
                    cancelState === "assigned" ? "cancel" : cancelState,
                  total_earnings: "0.00",
                  last_reconciled_at: previewData.snapshot_at,
                  external_status: "assigned",
                  currency_code: "INR",
                }
              : {}),
          },
          ...(withdrawn
            ? []
            : [
                {
                  ...application,
                  id: withdrawId,
                  title: "Second shift",
                  worker_action: "withdraw",
                },
              ]),
        ]);
      if (path === "/consulting")
        return send([
          invitation,
          {
            id: member,
            active: false,
            status: "invited",
            brief: "Past vacancy",
            target_count: 1,
          },
        ]);
      if (path === "/consulting/" + invitation.id + "/respond") {
        assert.equal(req.postDataJSON().accept, true);
        invitation.status = "accepted";
        invitation.job = "Design lead";
        return send({ id: invitation.id });
      }
      if (path === "/employer/consultants")
        return send([{ id: invitation.id, reference: "Consultant A" }]);
      if (path === "/employer/team")
        return send([
          {
            membership_id: member,
            display_name: "Example",
            recruiter_reference: "Recruiter A",
          },
        ]);
      if (path === "/employer/activity") return send([]);
      if (path === "/employer/jobs") {
        const data = req.postDataJSON();
        assert.equal(data.membership_id, member);
        assert.equal(data.consultant_membership_id, invitation.id);
        assert.equal(data.positions, 1);
        assert.deepEqual(
          data.questions,
          questions.map(({ prompt, type, required, options }) => ({
            prompt,
            type,
            required,
            options: options.map((o) => o.label),
          })),
        );
        job.id = data.posting_id;
        published = true;
        return send(
          {
            id: job.id,
            public_id: "JOB-TEST",
            question_count: data.questions.length,
          },
          201,
        );
      }
      if (path === "/analytics/progression") {
        progressionRequests++;
        assert.equal(u.searchParams.get("role"), expectedReportRole);
        if (blockHistory) return send({}, 403);
        const days = Number(u.searchParams.get("days"));
        const as_of = new Date("2026-04-01T00:00:00Z");
        const full = days === 90;
        const unknown = days === 10;
        return send({
          tenant_id: corruptHistory ? otherTenant : tenant,
          report_role: wrongRole ? "employer_admin" : expectedReportRole,
          as_of,
          since: new Date(+as_of - days * 86400000),
          submitted: full ? 100 : Number(unknown),
          speed: {
            joined_jobs: full ? 3 : 0,
            median_application_hours: full ? 24 : null,
            median_join_hours: full ? 340 : null,
            milestones: [7, 14, 30, 60].map((day, i) => ({
              day,
              eligible: full ? [7, 6, 4, 2][i] : Number(day <= days),
              applied: full ? [4, 4, 3, 2][i] : 0,
              joined: full ? [0, 1, 2, 1][i] : 0,
            })),
          },
          response: full
            ? {
                changed: 40,
                median_hours: 6,
                waiting: 60,
                overdue: 12,
                oldest_hours: 240,
              }
            : {
                changed: 0,
                median_hours: null,
                waiting: 0,
                overdue: 0,
                oldest_hours: null,
              },
          postings: full
            ? {
                posted_jobs: 8,
                post_applications: 70,
                jobs_with_applications: 5,
              }
            : {
                posted_jobs: days === 365 ? -1 : 2,
                post_applications: 0,
                jobs_with_applications: 0,
              },
          missing: Number(unknown),
          screen_to_shortlist: full ? 40 : 0,
          shortlist_to_interview: full ? 20 : 0,
          interview_to_offer: full ? 8 : 0,
          offer_to_join: full ? 5 : 0,
          stages: [
            ["applied", 60, 100],
            ["screening", 0, 40],
            ["shortlisted", 20, 40],
            ["interview", 12, 20],
            ["offered", 3, 8],
            ["joined", 5, 5],
            ["rejected", 0, 0],
            ["withdrawn", 0, 0],
          ].map(([key, current, reached]) => ({
            key,
            current: full ? current : Number(unknown && key === "applied"),
            reached: full ? reached : 0,
          })),
        });
      }
      if (path === "/campus/overview")
        return send({
          tenant_id: tenant,
          tenant_name: "Aarohan Institute",
          snapshot_at: grantedAt,
          applications: 7,
          students: 5,
          employers: 2,
          joined_students: 1,
          stages: { joined: 2, applied: 5 },
          drives: [
            {
              id: randomUUID(),
              title: "Graduate hiring",
              drive_status: "open",
              drive_code: "DEC-26",
              registration_start: null,
              registration_end: "2026-12-31T00:00:00Z",
              drive_date: null,
              min_cgpa: 7,
              max_active_backlogs: 0,
              assessed: 10,
              eligible: 1,
              ineligible: 3,
              opted_in: 2,
              opted_out: 1,
              placed: 3,
            },
          ],
        });
      if (path === "/analytics/overview") {
        overviewRequests++;
        if (holdOverview) await holdOverview;
        assert.ok(expectedReportRole);
        assert.equal(u.searchParams.get("role"), expectedReportRole);
        if (interruptOverview) return route.abort("connectionreset");
        if (revokeAccess) return send({}, 403);
        const body = structuredClone(previewData);
        if (movedFamily) body.category_months[0].label = "Software";
        body.report_role = wrongRole ? "employer_admin" : expectedReportRole;
        if (published && body.report_role === "tenant_admin") {
          body.metrics.total_jobs++;
          body.metrics.published_jobs++;
          body.metrics.applications_per_job = 14.47;
          body.jobs_by_status.find((r) => r.label === "published").value++;
          body.jobs_by_employment_type[0].value++;
          body.jobs_by_category[0].value++;
          body.open_job_age.bands[0].jobs++;
          body.open_job_age.bands[0].without_applications++;
        }
        if (body.report_role === "recruiter") {
          body.metrics.registered_candidates = null;
          body.registrations_by_month = [];
          if (teammateReviewed) body.applications_by_status.reverse();
          if (record.stage === "screening") {
            body.applications_by_status.find((r) => r.label === "applied")
              .value--;
            body.applications_by_status.find((r) => r.label === "screening")
              .value++;
          }
        }
        return send(body);
      }
      if (path === "/jobs" || path === "/recruiter/jobs") return send([job]);
      if (path === "/jobs/" + job.id)
        return send({
          ...job,
          questionnaire: true,
          forms: [
            { id: member, title: "Screening", required: true, questions },
          ],
        });
      if (path === "/jobs/" + job.id + "/applications") {
        assert.deepEqual(req.postDataJSON(), {
          cover_note: "My portfolio",
          answers: [
            { question_id: questions[0].id, value: "Data engineering" },
            { question_id: questions[1].id, value: "false" },
            { question_id: questions[2].id, options: [choiceA] },
            { question_id: questions[3].id, options: [choiceB] },
          ],
        });
        responses = req.postDataJSON();
        sent = true;
        return send(record, 201);
      }
      if (
        path ===
        "/recruiter/jobs/" + job.id + "/applications/" + record.id + "/review"
      ) {
        assert.equal(req.method(), "POST");
        assert.deepEqual(req.postDataJSON(), {
          row_version: record.row_version,
        });
        if (denied) return send({}, 409);
        return send({
          id: record.id,
          row_version: record.row_version,
          cover_note: responses.cover_note,
          answers: questions.map((q, i) => ({
            type: q.type,
            prompt: q.prompt,
            value: responses.answers[i].value ?? null,
            options: q.options
              .filter((o) => responses.answers[i].options.includes(o.id))
              .map((o) => o.label),
          })),
        });
      }
      if (path === "/applications/me") return send(sent ? [record] : []);
      if (path === "/recruiter/jobs/" + job.id + "/pipeline") {
        if (missingAssignment) return send({}, 404);
        const focus = u.searchParams.get("focus");
        const aged = record.stage === "applied";
        const matches =
          focus === "all" ||
          focus === record.stage ||
          (focus === "aged" && aged);
        return send({
          tenant_id: tenant,
          job_id: job.id,
          job_stage: job.stage,
          focus,
          page_offset: Number(u.searchParams.get("offset")),
          as_of: new Date(
            Date.parse(record.submitted_at) + 8 * 86400000,
          ).toISOString(),
          counts: { [record.stage]: 1 },
          total: corruptQueue ? 2 : 1,
          aged: aged ? 1 : 0,
          items: matches ? [record] : [],
        });
      }
      if (
        path.endsWith("/applications/" + record.id) &&
        req.method() === "PATCH"
      ) {
        assert.deepEqual(req.postDataJSON(), {
          stage: "screening",
          row_version: 1,
        });
        if (denied) return send({}, 409);
        record.stage = "screening";
        record.row_version++;
        return send(record);
      }
      return send({}, 404);
    });
    async function login(role, link) {
      expectedReportRole = {
        "Workspace admin": "tenant_admin",
        "Employer admin": "employer_admin",
        Recruiter: "recruiter",
      }[role];
      console.log("Testing", role);
      await p.goto(link || origin + "/login", { timeout: 90000 });
      const roleButton = p.getByRole("button", { name: role, exact: true });
      if (link)
        await roleButton.and(p.locator('[aria-pressed="true"]')).waitFor();
      else await roleButton.click();
      await p.locator(".enter").click();
      await p.waitForURL((u) => u.origin === origin && u.pathname === "/");
      await p
        .locator(".titleline, .entryForm [role=status]:not(:empty)")
        .first()
        .waitFor();
      if (await p.locator(".entryForm").count())
        throw Error("Fixture sign-in failed");
    }
    await login("Workspace admin", origin + "/insights#join?role=tenant_admin");
    const picker = p.getByLabel("Your workspaces", { exact: true });
    await picker.waitFor();
    assert.equal(await picker.inputValue(), "");
    assert.equal(await p.locator(".feature").count(), 0);
    await picker.selectOption(otherTenant);
    await p.getByText(/Could not open this workspace/).waitFor();
    assert.equal(await p.getByText("Share workspace access links").count(), 0);
    await p.getByRole("button", { name: "Check access again" }).click();
    await picker.waitFor();
    assert.equal(await picker.inputValue(), "");
    await picker.selectOption(tenant);
    await p.getByText("Share workspace access links").waitFor();
    await inspect("workspace selection");
    await p.getByText("Share workspace access links").click();
    const links = p
      .locator("details")
      .filter({ has: p.getByLabel("Recipient view") });
    await p.evaluate(() => {
      let value;
      Object.defineProperty(navigator, "clipboard", {
        value: {
          writeText: async (text) => {
            value = text;
          },
          readText: async () => value,
        },
      });
    });
    const copyLink = async (role) => {
      await p.getByLabel("Recipient view").selectOption(role);
      await links.getByRole("button", { name: /Copy view link/ }).click();
      await links.getByText(/Link copied/).waitFor();
      const link = await p.evaluate(() => navigator.clipboard.readText());
      assert.equal(
        link,
        origin + "/login#join?workspace=" + tenant + "&role=" + role,
      );
      return link;
    };
    const studentLink = await copyLink("student");
    const employerLink = await copyLink("employer_admin");
    const campusLink = await copyLink("placement_officer");
    await p.getByRole("link", { name: "Activity", exact: true }).click();
    const copyReport = p.locator(".tools").filter({
      has: p.getByText(
        "Compare submissions with new active workspace affiliations.",
        { exact: true },
      ),
    });
    await copyReport.getByRole("button", { name: /Copy view link/ }).click();
    await copyReport.getByText(/Link copied/).waitFor();
    const reportLink = await p.evaluate(() => navigator.clipboard.readText());
    assert.equal(
      reportLink,
      origin + "/login#activity?workspace=" + tenant + "&role=tenant_admin",
    );
    await p.getByText("Publish a job and assign a recruiter").click();
    await p.getByLabel("Job title", { exact: true }).fill(job.title);
    await p.getByLabel("Job description").fill(job.description);
    await p.getByLabel(/Invite a consultant/).selectOption(invitation.id);
    await p.getByLabel("Company and recruiter").selectOption(member);
    await p.locator('input[name="city"]').fill("Bengaluru");
    const addQuestion = () =>
      p.getByText("Add screening question", { exact: true }).click();
    for (const [i, q] of questions.entries()) {
      await addQuestion();
      const part = p.getByRole("region", {
        name: "Screening question " + (i + 1),
        exact: true,
      });
      await part.getByLabel("Question prompt").fill(q.prompt);
      await part.getByLabel("Answer format").selectOption(q.type);
      if (q.options.length)
        await part
          .getByLabel(/Answer options/)
          .fill(q.options.map((o) => o.label).join("\n"));
    }
    await addQuestion();
    await p.getByLabel("Remove question 5").click();
    await p.getByLabel("Move question 2 up").click();
    assert.equal(
      await p.getByLabel("Question prompt").first().inputValue(),
      "Remote work",
    );
    await p.getByLabel("Move question 1 down").click();
    const tools = p.getByLabel(/Answer options/).last();
    const beforePublication = overviewRequests;
    await tools.fill("Python\npython");
    await p.getByText("Publish and assign", { exact: true }).click();
    await p.getByText(/has duplicate options/).waitFor();
    await inspect("posting form validation");
    assert.equal(published, false);
    assert.equal(overviewRequests, beforePublication);
    await tools.fill("PostgreSQL\nPython");
    await p.getByText("Preview as candidate").click();
    await p.getByRole("checkbox", { name: "PostgreSQL" }).waitFor();
    assert.ok(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    await p.getByText("Publish and assign", { exact: true }).click();
    await p.getByText(/Published · JOB-TEST/).waitFor();
    await p.getByText(/Screening questions published · 4/).waitFor();
    assert.ok(published);
    await p.getByRole("link", { name: "Overview", exact: true }).click();
    await p
      .locator(".metric-card")
      .filter({ hasText: "Published jobs" })
      .getByText("125", { exact: true })
      .waitFor();
    assert.equal(overviewRequests, beforePublication + 1);
    await p.getByText(/Published · JOB-TEST/).waitFor();
    await p.getByText("Manage gigs and assignments").click();
    await p.getByRole("button", { name: "Gig outcomes", exact: true }).click();
    const gigOutcomes = p.getByRole("region", { name: "Gig acceptance" });
    await gigOutcomes.getByText("4 of 8 applications").waitFor();
    await gigOutcomes.getByText("1 of 4 assignments").waitFor();
    const shifts = p.getByRole("region", { name: "Gig completion" });
    await shifts
      .getByText("1 of 2 workers completed multiple shifts")
      .waitFor();
    await shifts.getByText("3 of 6 due assignments").waitFor();
    const fill = p.getByRole("region", { name: "Time to fill" });
    await fill.getByText("36 h", { exact: true }).waitFor();
    await fill.getByText("120 h", { exact: true }).waitFor();
    await fill.getByRole("button", { name: "One place" }).click();
    assert.equal(await fill.getByText("0 h", { exact: true }).count(), 2);
    await inspect("gig fill times");
    await p
      .getByRole("group", { name: "Gig submission window" })
      .getByText("10 days")
      .click();
    await fill.getByText(/No non-cancelled requests/).waitFor();
    await p.getByRole("button", { name: "Gig requests", exact: true }).click();
    await p.getByText("Post a gig", { exact: true }).click();
    await p.getByLabel("Gig title").fill(shift.title);
    await p.getByLabel("Work description").fill(shift.description);
    await p.getByLabel("Starts", { exact: true }).fill("2034-04-01T08:00");
    await p.getByLabel("Ends", { exact: true }).fill("2034-04-01T12:00");
    await p.getByLabel("Rate per worker").fill(shift.price);
    await p.getByText("Publish gig", { exact: true }).click();
    await p.getByText("Gig published.").waitFor();
    assert.ok(posted);
    async function openPersonal(role, action) {
      await login(role);
      await p.getByLabel("Employer workspace ID").fill(tenant);
      await p.getByText(action, { exact: true }).click();
    }
    await openPersonal("Gig worker", "Open gigs");
    const gigPanel = p.getByRole("region", { name: "Marketplace" });
    await gigPanel.getByText("My outcomes", { exact: true }).click();
    await gigOutcomes.getByText("2 of 4 applications").waitFor();
    await gigOutcomes.getByText("1 of 2 assignments").waitFor();
    assert.equal(await fill.count(), 0);
    await shifts.getByText("2 of 3 completions").waitFor();
    await shifts.getByText("Overdue 2").waitFor();
    assert.equal(await shifts.getByText("Repeat worker rate").count(), 0);
    await inspect("personal gig outcomes");
    await gigPanel.getByText("10 days", { exact: true }).click();
    await gigOutcomes.getByText(/No gig applications/).waitFor();
    await shifts.getByText(/No assignments due/).waitFor();
    await gigPanel.getByText("30 days", { exact: true }).click();
    await gigPanel.getByText(/could not be reconciled/).waitFor();
    assert.equal(await shifts.count(), 0);
    await gigPanel.getByText("90 days", { exact: true }).click();
    await shifts.getByText("Overdue 2").waitFor();
    await gigPanel.getByText("365 days", { exact: true }).click();
    await gigPanel.getByText(/could not be reconciled/).waitFor();
    assert.equal(await gigOutcomes.count(), 0);
    await gigPanel.getByText("Open gigs", { exact: true }).click();
    await p.getByText("Schedule conflict").waitFor();
    await p.getByText("Apply for this shift").click();
    await p.getByLabel("Note to employer").fill("Available");
    await inspect("gig application");
    await p.getByText("Submit gig application").click();
    await p.getByText(/Application submitted. Check/).waitFor();
    await p.getByText("My applications", { exact: true }).click();
    await p
      .locator(".marketplace b")
      .filter({ hasText: /applied/i })
      .first()
      .waitFor();
    await p.getByText("Withdraw application", { exact: true }).click();
    await p.getByText("Confirm withdrawal", { exact: true }).click();
    await p.getByText("Gig application withdrawn.").waitFor();
    assert.ok(withdrawn);
    await login("Workspace admin");
    await picker.selectOption(tenant);
    await p.getByText("Manage gigs and assignments").click();
    await p.getByText("Review workers").click();
    const reserve = async () => {
      const first = p
        .locator(".marketplace article")
        .filter({ hasText: "Worker A" });
      await first.getByText("Review assignment").click();
      await first.getByText("Confirm assignment").click();
    };
    await reserve();
    await p.getByText(/This action is unavailable/).waitFor();
    assert.ok(!accepted);
    conflict = false;
    await reserve();
    await p.getByText(/0 of 1 places remaining/).waitFor();
    assert.ok(accepted);
    await p.getByText("100.0% reserved", { exact: true }).waitFor();
    await p.getByText("Review workers").click();
    const extra = p
      .locator(".marketplace article")
      .filter({ hasText: "Worker B" });
    await extra.getByText("Review assignment").click();
    await extra.getByText(/All places are reserved/).waitFor();
    assert.equal(await extra.getByText("Confirm assignment").count(), 0);
    await extra.getByText("Reject application").click();
    await p.getByText("Gig application rejected.").waitFor();
    assert.ok(rejected);

    await openPersonal("Gig worker", "Open gigs");
    await p.getByText("My applications", { exact: true }).click();
    await p.getByText("Total · INR 0.00").waitFor();
    const market = p.locator(".marketplace");
    await market.getByText("Cancel shift", { exact: true }).click();
    await market.getByText("Confirm cancellation").click();
    await market.getByText(/Your time and place remain reserved/).waitFor();
    assert.equal(shift.accepted_count, 1);
    assert.equal(
      await market.getByText("Cancel shift", { exact: true }).count(),
      0,
    );
    cancelState = "cancelled";
    await market.getByText("Refresh").click();
    await market.locator("b").filter({ hasText: "cancelled" }).waitFor();
    await market.getByText("Earnings", { exact: true }).click();
    await market.getByText("INR 0.00", { exact: true }).waitFor();
    await market.getByText("0 of 2 records reporting").waitFor();
    await market.getByText("USD", { exact: true }).click();
    await market.getByText("USD 12,345,678,901,234,567.89").waitFor();
    assert.ok(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    invalidTotals = true;
    await market.getByText("Refresh").click();
    await market.getByText("USD", { exact: true }).click();
    await market.getByText(/Earnings could not be reconciled/).waitFor();
    await openPersonal("Consultant", "Open briefs");
    const buttons = p.getByText("Accept brief", { exact: true });
    await buttons.last().waitFor();
    assert.ok(await buttons.last().isDisabled());
    await inspect("consultant briefs");
    await buttons.first().click();
    await p
      .locator(".marketplace h3")
      .filter({ hasText: "Design lead" })
      .waitFor();
    assert.equal(invitation.status, "accepted");
    assert.ok(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    console.log(
      "Gig posting, schedule, application, conflict, assignment and brief response passed",
    );
    await login("Billing admin");
    await p.getByText("Nila Analytics", { exact: true }).first().waitFor();
    await p.getByText("Review balance difference").waitFor();
    await p
      .getByRole("region", { name: "Net collections" })
      .getByText("INR 7,500.00", { exact: true })
      .waitFor();
    await p.getByText("INR 3,849.23").waitFor();
    await inspect("billing reconciliation");
    await p.getByText(/10 of 10 seats|10 \/ 10 seats/).waitFor();
    const licences = p.getByRole("region", { name: "Licence seat usage" });
    await licences.getByText("100%", { exact: true }).waitFor();
    await licences
      .getByText(/Allocations without current coverage · 10/)
      .waitFor();
    await licences.getByText("0", { exact: true }).waitFor();
    await p.getByText("USD", { exact: true }).click();
    await p.getByText("USD 1,200.01").waitFor();
    await p.getByText(/Collections unavailable/).waitFor();
    assert.equal(
      await p.getByRole("region", { name: "Net collections" }).count(),
      0,
    );
    assert.equal(await p.getByText("INR 3,849.23").count(), 0);
    assert.ok(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    await login("Platform admin");
    await p.getByText("History can be changed").waitFor();
    await p.getByText("1 of 2 tables need review").waitFor();
    await inspect("platform checks");
    console.log(
      "Currency separation, balance mismatch, seat usage and runtime warning passed",
    );
    await login("Candidate");
    await p.getByLabel("Employer workspace ID").fill(tenant);
    await p.getByText("Open jobs", { exact: true }).click();
    await p.getByText(/View job/).click();
    await p.getByLabel(/Your experience/).fill("Data engineering");
    await p.getByLabel(/Remote work/).selectOption("false");
    await p.getByLabel(/Preferred shift/).selectOption(choiceA);
    await p.getByText("Submit application").click();
    await p.getByText(/Answer the required question in Screening/).waitFor();
    const skillGroup = p.locator('.screening fieldset[aria-invalid="true"]');
    await skillGroup.locator("input:focus").waitFor();
    assert.equal(
      await skillGroup.getAttribute("aria-describedby"),
      "screening-problem",
    );
    assert.equal(
      await p.getByLabel(/Your experience/).inputValue(),
      "Data engineering",
    );
    await inspect("screening validation");
    assert.ok(!sent);
    await p.getByRole("checkbox", { name: "PostgreSQL" }).check();
    assert.equal(await p.locator("#screening-problem").count(), 0);
    await p.getByLabel(/Cover note/).fill("My portfolio");
    await p.getByText("Submit application").click();
    await p.getByText("Application submitted.").waitFor();
    await p.getByText("Withdraw", { exact: true }).waitFor();
    assert.ok(sent);
    await p.getByText("My profile", { exact: true }).click();
    await p.getByLabel("Full name").waitFor();
    await inspect("candidate profile");
    await p.getByText("Save profile", { exact: true }).click();
    await p.getByText("Profile saved.").waitFor();
    await p.getByRole("button", { name: "Private phone", exact: true }).click();
    await p.getByLabel("Number country").selectOption("IN");
    await p.getByLabel("International phone").fill("+14155550100");
    await inspect("private phone");
    await p.getByText("Save private phone").click();
    await p.getByText(/Use .91 followed/).waitFor();
    assert.equal(phoneWrites, 0);
    await p.getByLabel("International phone").fill("+919999000456");
    await p.getByText("Save private phone").click();
    await p.getByText("Ending in 0456").waitFor();
    assert.equal(await p.getByLabel("International phone").inputValue(), "");
    assert.ok(!(await p.locator("body").innerText()).includes("9999000456"));
    await p.getByLabel("International phone").fill("+919999000789");
    await p.getByText("Replace phone").click();
    await p.getByText(/This contact changed/).waitFor();
    await p.locator(".workbench").getByText("Refresh", { exact: true }).click();
    await p.getByText("Remove phone").click();
    await p.getByText("Add a phone number").waitFor();
    assert.equal(phoneWrites, 3);
    assert.equal(phone, null);
    console.log(
      "Private contact validation, redaction, stale write and removal passed",
    );
    await login("Recruiter");
    await p.getByText("Nila Analytics", { exact: true }).first().waitFor();
    await p.getByText(/Assigned jobs only/).waitFor();
    // A localised timestamp and a wider monospace font must fit on small phones.
    await p.setViewportSize({ width: 320, height: 720 });
    await p.getByRole("link", { name: "Sources", exact: true }).click();
    const comparison = p.getByRole("region", { name: "Source outcomes" });
    const direct = comparison.getByRole("button", { name: /Direct/ });
    await direct.getByText("1.64%").waitFor();
    await direct.click();
    await p.locator("#aging").getByText("240", { exact: true }).waitFor();
    await comparison.getByLabel("Source measure").selectOption("share");
    await direct.getByText("30.88%").waitFor();
    await p.getByLabel("Submission period").selectOption("recent");
    assert.equal(await direct.getAttribute("aria-pressed"), "false");
    await comparison.getByLabel("Source measure").selectOption("rate");
    await direct.getByText("1.21%").waitFor();
    await inspect("recruiter sources");
    assert.ok(
      await comparison.evaluate((el) => el.scrollWidth <= el.clientWidth),
    );
    await p.getByRole("link", { name: "Overview", exact: true }).click();
    assert.ok(
      await p.locator(".topbar .report-badge").evaluate((badge) => {
        const bounds = badge.getBoundingClientRect();
        return (
          bounds.left >= 0 &&
          bounds.right <= innerWidth &&
          badge.scrollWidth <= badge.clientWidth
        );
      }),
      "Recruiter scope and timestamp overflow the mobile header",
    );
    await p.setViewportSize({ width: 390, height: 890 });
    await p.locator("#headline").waitFor();
    await inspect("recruiter overview");
    assert.equal(
      await p.getByText("Active affiliations", { exact: true }).count(),
      0,
    );
    await p.getByRole("link", { name: "Activity", exact: true }).click();
    await p.getByText("Monthly submissions to your assigned jobs.").waitFor();
    const outcomes = p.getByRole("region", {
      name: "Joined share by submission month",
    });
    await outcomes
      .getByText("68 of 2,706 applications marked joined.")
      .waitFor();
    await outcomes
      .getByRole("button", { name: /Dec 2026, partial month/ })
      .click();
    await outcomes.getByText("1 of 374 applications marked joined.").waitFor();
    await outcomes.getByText("0.27%", { exact: true }).waitFor();
    await p.getByLabel("Monthly series").selectOption("3");
    await outcomes.getByText("11 of 962 applications marked joined.").waitFor();
    assert.equal(await outcomes.getByRole("button").count(), 3);
    await p.getByLabel("Monthly series").selectOption("12");
    assert.equal(
      await p.getByText("New active affiliations", { exact: true }).count(),
      0,
    );
    corruptQueue = true;
    await p.getByText(/Review applications/).click();
    await p.getByText(/Application totals could not be verified/).waitFor();
    assert.equal(await p.getByText("Review responses").count(), 0);
    corruptQueue = false;
    await p.locator(".workbench").getByText("Refresh", { exact: true }).click();
    const pipeline = p.getByRole("region", {
      name: "Visible applications by current stage",
    });
    await pipeline.getByText(/Applied 7.*days ago/).click();
    await pipeline.getByText(/1 matching.*Applied/).waitFor();
    assert.ok(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    await pipeline.getByText("All stages").click();
    assert.equal(await p.getByText("My portfolio").count(), 0);
    await p.getByText("Review responses").click();
    for (const answer of [
      "Data engineering",
      "No",
      "Morning",
      "PostgreSQL",
      "My portfolio",
    ]) {
      await p
        .locator(".answerReview")
        .getByText(answer, { exact: true })
        .waitFor();
    }
    await inspect("recruiter review");
    await p.getByText("Hide responses").click();
    denied = true;
    await p.getByText("Review responses").click();
    await p
      .locator(".answerReview")
      .getByText(/record changed or the action/)
      .waitFor();
    assert.equal(await p.locator(".answerReview dd").count(), 0);
    await p.locator(".workbench").getByText("Refresh", { exact: true }).click();
    console.log(
      "Screening authoring, preview, application and restricted review passed",
    );
    const update = async () => {
      await p.getByLabel("Next stage").selectOption("screening");
      await p.getByText("Update", { exact: true }).click();
    };
    const beforeStage = overviewRequests;
    denied = true;
    await update();
    await p.getByText(/record changed or the action/).waitFor();
    assert.equal(overviewRequests, beforeStage);
    await p.locator(".workbench").getByText("Refresh", { exact: true }).click();
    denied = false;
    let release;
    holdOverview = new Promise((resolve) => {
      release = resolve;
    });
    await update();
    await p
      .locator(".workbench article b")
      .filter({ hasText: "screening" })
      .waitFor();
    assert.equal(record.row_version, 2);
    try {
      await p.getByText(/Stage saved. Updating hiring reports/).waitFor();
      assert.equal(
        await p.locator(".report-badge, .metric-card, .outcomeRate").count(),
        0,
      );
    } finally {
      release();
      holdOverview = null;
    }
    await outcomes
      .getByText("68 of 2,706 applications marked joined.")
      .waitFor();
    assert.equal(overviewRequests, beforeStage + 1);
    await p.getByRole("link", { name: "Overview", exact: true }).click();
    await p
      .locator("#stage-list")
      .getByText("screening", { exact: true })
      .click();
    await p.locator("#headline").getByText("521", { exact: true }).waitFor();
    await p
      .locator("#stage-list")
      .getByText("applied", { exact: true })
      .click();
    await p.locator("#headline").getByText("849", { exact: true }).waitFor();
    await pipeline.getByRole("button", { name: /screening.*1/i }).click();
    await pipeline.getByText(/1 matching.*screening/).waitFor();
    assert.ok(
      await pipeline
        .getByRole("button", { name: /Applied 7.*days ago/ })
        .isDisabled(),
    );
    await p.getByRole("link", { name: "Top jobs", exact: true }).click();
    const capacity = p.getByRole("region", { name: "Posting capacity" });
    await capacity.getByText("1 over capacity", { exact: true }).waitFor();
    await capacity.getByLabel("Rank postings").selectOption("excess");
    assert.match(
      await capacity.locator("article").first().innerText(),
      /Operations Associate/,
    );
    await capacity.getByLabel("Search jobs").fill("ROLE-03");
    await capacity.getByText("6 of 6", { exact: true }).waitFor();
    await capacity.getByRole("button", { name: "Gaps only" }).click();
    await capacity.getByText("No matching jobs.").waitFor();
    await capacity.getByLabel("Search jobs").fill("");
    assert.equal(await capacity.locator("article").count(), 2);
    assert.ok(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    await p.getByRole("link", { name: "Demand", exact: true }).click();
    const age = p.getByRole("region", { name: "Open job age" });
    await age.getByText("36%", { exact: true }).waitFor();
    await age.getByLabel("Open longer than").selectOption("90");
    await age.getByText("3%", { exact: true }).waitFor();
    await age.getByText(/124 published jobs become 100 open jobs/).click();
    await age.getByText("Over capacity", { exact: true }).waitFor();
    await age.getByText(/Review capacity on 1 posting/).waitFor();
    await p
      .getByRole("button", { name: "Jan 2026 · Applications · 120" })
      .waitFor();
    await inspect("job demand");
    await p.getByRole("link", { name: "Progression", exact: true }).click();
    await p.getByText("62.5%", { exact: true }).waitFor();
    await p.getByText("Screen to shortlist", { exact: true }).waitFor();
    const conversion = p.getByRole("region", { name: "Stage conversion" });
    await conversion
      .getByText("5 of 8 progressed · 3 without a matching later event")
      .waitFor();
    const offers = conversion
      .locator(".conversionRow")
      .filter({ hasText: "Offer to join" });
    const widths = () =>
      offers
        .locator("i")
        .evaluateAll((nodes) => nodes.map((n) => n.style.width));
    assert.deepEqual(await widths(), ["62.5%", "37.5%"]);
    await conversion
      .getByRole("button", { name: "Application counts" })
      .click();
    assert.deepEqual(await widths(), ["12.5%", "7.5%"]);
    await offers.getByText("5", { exact: true }).waitFor();
    await conversion.getByRole("button", { name: "Conversion rate" }).click();
    await inspect("stage conversion");
    await p
      .locator(".cohortSummary")
      .getByText("6 h", { exact: true })
      .waitFor();
    await p.getByText("12 waiting over 7 days").waitFor();
    await p
      .locator(".cohortSummary")
      .getByText("8.75", { exact: true })
      .waitFor();
    await p.getByText("3 with no applications.").waitFor();
    const speed = p.getByRole("region", { name: "Hiring speed" });
    await speed.getByText("2 of 4 postings", { exact: true }).waitFor();
    await speed.getByRole("button", { name: "Day 14" }).click();
    await speed.getByText("1 of 6 postings", { exact: true }).waitFor();
    await speed.getByText("14.2 days", { exact: true }).waitFor();
    await p.getByText("20 currently here · 20%").waitFor();
    await p.locator(".stageRow").filter({ hasText: "offered" }).click();
    await p.getByText("8 of 100 applications reached this stage.").waitFor();
    const exportReport = p.getByRole("button", {
      name: "Refresh and export CSV",
    });
    const priorRequests = progressionRequests;
    const download = p.waitForEvent("download");
    await exportReport.click();
    const file = await download;
    assert.equal(progressionRequests, priorRequests + 1);
    const csv = await require("node:fs/promises").readFile(
      await file.path(),
      "utf8",
    );
    assert.match(csv, /Offer to join,62.5,percent,5,8,/);
    assert.match(
      csv,
      /Offer to join without recorded progression,3,applications,/,
    );
    assert.match(csv, /Join by day 14,16\.66\d+,percent,1,6,/);
    assert.match(
      csv,
      /Applications per posting,8.75,applications per job,70,8,/,
    );
    assert.equal(csv.includes(tenant), false);
    assert.equal(exports.length, 1);
    wrongRole = true;
    await exportReport.click();
    await p.getByText("Could not verify this report.").waitFor();
    assert.equal(exports.length, 1);
    wrongRole = false;
    await p
      .locator(".progression")
      .getByText("30 days", { exact: true })
      .click();
    await p.getByText("No submissions in this period.").waitFor();
    await p
      .locator(".progression")
      .getByText("90 days", { exact: true })
      .click();
    await p.getByText("62.5%", { exact: true }).waitFor();
    corruptHistory = true;
    await exportReport.click();
    await p.getByText("Could not verify this report.").waitFor();
    assert.equal(await exportReport.isDisabled(), true);
    assert.equal(await p.locator(".cohortSummary").count(), 0);
    corruptHistory = false;
    assert.ok(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    await p
      .locator(".progression")
      .getByText("30 days", { exact: true })
      .click();
    await p.getByText("No submissions in this period.").waitFor();
    await p.getByText("2 with no applications.").waitFor();
    await speed.getByText("0 of 1 posting", { exact: true }).waitFor();
    await speed.getByRole("button", { name: "Day 60" }).click();
    await speed.getByText(/No postings have reached day 60/).waitFor();
    await p
      .locator(".progression")
      .getByText("10 days", { exact: true })
      .click();
    await p.getByText("First change unknown for 1").waitFor();
    await p
      .getByText(/Stage arrivals and conversions are unavailable/)
      .waitFor();
    assert.equal(
      await p.locator(".stageFocus strong").textContent(),
      "Unavailable",
    );
    await p
      .locator(".progression")
      .getByText("365 days", { exact: true })
      .click();
    await p.getByText("Could not verify this report.").waitFor();
    assert.equal(await p.locator(".cohortSummary").count(), 0);
    console.log(
      "Stage order, response age, empty postings, unknown history and invalid reports passed",
    );
    revokeAccess = true;
    await p.getByRole("button", { name: "Refresh data", exact: true }).click();
    await p.getByText(/Could not open this workspace/).waitFor();
    assert.equal(await p.locator(".progression").count(), 0);
    assert.equal(
      await p.getByText("Nila Analytics", { exact: true }).count(),
      0,
    );
    revokeAccess = false;
    wrongRole = true;
    await p.getByRole("button", { name: "Check access again" }).click();
    await p.getByText(/Could not open this workspace/).waitFor();
    assert.equal(
      await p.locator(".feature, .progression, .workbench").count(),
      0,
    );
    wrongRole = false;
    await p.getByRole("button", { name: "Check access again" }).click();
    await p.getByText(/Assigned jobs only/).waitFor();
    missingAssignment = true;
    await p.getByText(/Review applications/).click();
    await p.getByText(/Could not open this workspace/).waitFor();
    assert.equal(await p.locator(".workbench, .feature").count(), 0);
    missingAssignment = false;
    await p.getByRole("button", { name: "Check access again" }).click();
    await p.getByText(/Assigned jobs only/).waitFor();
    // Access can be revoked between the committed stage update and the
    // following overview read. Neither the old report nor the queue may stay.
    record.stage = "applied";
    record.row_version = 1;
    await p.getByText(/Review applications/).click();
    await p.getByLabel("Next stage").waitFor();
    revokeAccess = true;
    await update();
    await p.getByText(/Change saved\. Could not open this workspace/).waitFor();
    assert.equal(record.row_version, 2);
    assert.equal(
      await p
        .locator(".workbench,.report-badge,.metric-card,.progression")
        .count(),
      0,
    );
    revokeAccess = false;
    await p.getByRole("button", { name: "Check access again" }).click();
    await p.getByText(/Assigned jobs only/).waitFor();
    interruptOverview = true;
    await p.getByRole("button", { name: "Refresh data", exact: true }).click();
    await p.getByText(/Could not open this workspace/).waitFor();
    assert.equal(
      await p.locator(".feature,.workbench,.metric-card").count(),
      0,
    );
    assert.doesNotMatch(
      await p.locator("main").innerText(),
      /Synthetic example|Nila Analytics/,
    );
    interruptOverview = false;
    await login("Workspace admin");
    await picker.selectOption(tenant);
    await p.getByRole("link", { name: "Progression", exact: true }).click();
    await p.getByText("62.5%", { exact: true }).waitFor();
    await inspect("progression");
    blockHistory = true;
    await exportReport.click();
    await p.getByText(/Could not open this workspace/).waitFor();
    assert.equal(await p.locator(".progression, .feature").count(), 0);
    assert.equal(
      await p.getByText("Nila Analytics", { exact: true }).count(),
      0,
    );
    assert.equal(exports.length, 1);
    blockHistory = false;
    console.log(
      "Progression export reconciled. Denied and mismatched reports produced no download.",
    );
    await login("Placement officer");
    await p.getByText(/No active workspace for this role/).waitFor();
    deniedDirectory = true;
    await login("Recruiter");
    await p.getByText(/Could not load your workspace list/).waitFor();
    deniedDirectory = false;
    await p.getByRole("button", { name: "Retry lookup" }).click();
    await p.getByText("Nila Analytics", { exact: true }).first().waitFor();
    await p.getByRole("link", { name: "Demand", exact: true }).click();
    const families = p.getByRole("region", { name: "Job category analysis" });
    const exportFamily = families.getByRole("button", { name: /Export CSV/ });
    const printFamily = families.getByRole("button", { name: "Print / PDF" });
    await families.getByLabel("Submission month").selectOption("2026-01");
    await families.getByRole("button", { name: /Unclassified 120/ }).click();
    const beforeFamily = overviewRequests;
    const familyDownload = p.waitForEvent("download");
    await exportFamily.click();
    const familyCsv = await require("node:fs/promises").readFile(
      await (await familyDownload).path(),
      "utf8",
    );
    assert.equal(overviewRequests, beforeFamily + 1);
    assert.deepEqual(familyCsv.split("\r\n").slice(1), [
      '2026-01,"Unclassified",120,5,recruiter,' + previewData.snapshot_at,
    ]);
    assert.ok(!familyCsv.includes(tenant));
    movedFamily = true;
    await exportFamily.click();
    await families.getByText(/The data changed/).waitFor();
    assert.equal(
      await families.getByLabel("Submission month").inputValue(),
      "",
    );
    await families.getByRole("button", { name: /Software 120/ }).waitFor();
    assert.equal(exports.length, 2);
    await p.evaluate(() => {
      window.print = () => {
        window.printCalls = (window.printCalls || 0) + 1;
      };
    });
    await printFamily.click();
    await p.waitForFunction(() => window.printCalls === 1);
    await p.emulateMedia({ media: "print" });
    assert.ok(await families.isVisible());
    assert.ok(!(await p.locator(".workbench").isVisible()));
    await p.emulateMedia({ media: "screen" });
    revokeAccess = true;
    await printFamily.click();
    await p.getByText(/Could not open this workspace/).waitFor();
    assert.equal(await p.evaluate(() => window.printCalls), 1);
    assert.equal(await families.count(), 0);
    movedFamily = false;
    revokeAccess = false;
    await p.getByRole("button", { name: "Check access again" }).click();
    await p.getByRole("link", { name: "Demand", exact: true }).click();
    wrongRole = true;
    await exportFamily.click();
    await p.getByText(/Could not open this workspace/).waitFor();
    assert.equal(exports.length, 2);
    assert.equal(await families.count(), 0);
    wrongRole = false;
    console.log(
      "Category exports, refreshed assignments, role mismatch and denied print passed",
    );
    const beforeLinks = directoryCalls;
    await login("Workspace admin", reportLink);
    await p.getByText("New active affiliations", { exact: true }).waitFor();
    assert.equal(new URL(p.url()).hash, "#activity");
    await login("Student", studentLink);
    await p.getByText("My profile", { exact: true }).waitFor();
    assert.equal(
      await p.getByLabel("Employer workspace ID").inputValue(),
      tenant,
    );
    await p.getByText("My applications", { exact: true }).click();
    await p.getByText("Share with university").click();
    await p.getByLabel("University", { exact: true }).selectOption(university);
    await p.getByLabel("Share for").selectOption("30");
    await inspect("student consent");
    await p.getByText("Share application", { exact: true }).click();
    await p.getByText(/Application shared until/).waitFor();
    await p.getByText("Revoke placement access").click();
    await p.getByText("Placement sharing stopped.").waitFor();
    await p.getByText(/Sharing off/).waitFor();
    assert.equal(shared, false);
    await login("Employer admin", employerLink);
    await p.getByText("Manage gigs and assignments").waitFor();
    await inspect("employer overview");
    await login("Placement officer", campusLink);
    await p.getByRole("region", { name: "Placement report" }).waitFor();
    await p.getByText("20.0%", { exact: true }).waitFor();
    await p.getByText("Graduate hiring").waitFor();
    await p.locator(".mix-item").filter({ hasText: "joined" }).click();
    await p.getByText("2 applications · joined").waitFor();
    await p.getByText("Dates and criteria").click();
    await p.getByText(/Maximum active backlogs 0/).waitFor();
    await inspect("campus report");
    assert.equal(directoryCalls, beforeLinks);
    assert.ok(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    await p.getByLabel("Drive status").selectOption("Completed");
    await p.getByText("No drives match this status.").waitFor();
    assert.equal(
      await p.getByRole("navigation", { name: "Hiring reports" }).count(),
      0,
    );
    assert.equal(await p.getByText("Manage gigs and assignments").count(), 0);
    console.log(
      "Copied role links and student, employer and placement views passed",
    );
    await p.evaluate(() => {
      window.dispatchEvent(
        new PageTransitionEvent("pagehide", { persisted: true }),
      );
      if (!document.documentElement.hidden)
        throw Error("History snapshot remained visible");
      window.dispatchEvent(
        new PageTransitionEvent("pageshow", { persisted: true }),
      );
    });
    await p.waitForURL(origin + "/login");
    await p.locator(".entryForm").waitFor();
    await p.goto(reportLink);
    await p
      .getByRole("button", { name: "Workspace admin", exact: true })
      .and(p.locator('[aria-pressed="true"]'))
      .waitFor();
    assert.equal(
      await p.getByRole("region", { name: "Placement report" }).count(),
      0,
    );
    record.stage = "applied";
    record.row_version = 1;
    await login("Recruiter");
    const interval = p.getByLabel("Report refresh", { exact: true });
    await interval.waitFor();
    assert.equal(await interval.inputValue(), "0");
    const initialReads = overviewRequests;
    const selectedStatus = p
      .locator("#stage-list")
      .getByText("screening", { exact: true });
    await selectedStatus.click();
    await p.locator("#headline").getByText("520", { exact: true }).waitFor();
    await p.getByText(/Review applications/).click();
    const draft = p.getByLabel("Next stage");
    await draft.selectOption("shortlisted");
    await p.clock.install();
    await p.clock.fastForward(61000);
    assert.equal(overviewRequests, initialReads);
    await interval.selectOption("1");
    const unchanged = p.waitForResponse((r) => r.url().includes("/pipeline?"));
    await p.clock.fastForward(61000);
    await unchanged;
    assert.equal(await draft.inputValue(), "shortlisted");
    const visibility = (hidden) =>
      p.evaluate((value) => {
        Object.defineProperty(document, "hidden", {
          configurable: true,
          value,
        });
        document.dispatchEvent(new Event("visibilitychange"));
      }, hidden);
    await visibility(true);
    teammateReviewed = true;
    record.stage = "screening";
    record.row_version++;
    await p.clock.fastForward(125000);
    assert.equal(overviewRequests, initialReads + 1);
    await visibility(false);
    await p.locator("#headline").getByText("521", { exact: true }).waitFor();
    await p
      .locator(".workbench article b")
      .filter({ hasText: "screening" })
      .waitFor();
    assert.equal(await draft.inputValue(), "");
    assert.equal(await selectedStatus.getAttribute("aria-pressed"), "true");
    assert.equal(overviewRequests, initialReads + 2);
    await p.getByRole("link", { name: "Demand", exact: true }).click();
    await p.getByText(/Scheduled refresh pauses/).waitFor();
    await p.clock.fastForward(65000);
    assert.equal(overviewRequests, initialReads + 2);
    await p.getByRole("link", { name: "Overview", exact: true }).click();
    await selectedStatus.waitFor();
    assert.equal(await interval.inputValue(), "1");
    await interval.selectOption("5");
    await p.clock.fastForward(245000);
    assert.equal(overviewRequests, initialReads + 2);
    revokeAccess = true;
    await p.clock.fastForward(61000);
    await p.getByText(/Could not open this workspace/).waitFor();
    assert.equal(
      await p.locator(".feature,.workbench,#reportInterval").count(),
      0,
    );
    assert.equal(overviewRequests, initialReads + 3);
    console.log(
      "Scheduled reports, hidden tabs, reordered statuses and revoked access passed",
    );
    console.log("Workspace accessibility findings", violations);
    assert.deepEqual(violations, []);
    assert.deepEqual(errors, []);
    console.log(
      "Mock identity, workspace selection, application, stale decision and stage update passed",
    );
  } finally {
    await b.close();
  }
})().catch((e) => {
  console.error(
    e.message.split("\n")[0],
    e.stack
      .split("\n")
      .filter((x) => x.includes("hiring.cjs"))
      .slice(-1),
  );
  process.exitCode = 1;
});
