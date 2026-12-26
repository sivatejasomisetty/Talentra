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
const origin = "http://127.0.0.1:3184",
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
    p.on("pageerror", (e) => errors.push(e.name));
    p.on("dialog", (d) => d.accept());
    const tenant = previewData.tenant_id,
      member = randomUUID();
    const job = {
      id: randomUUID(),
      title: "Data engineer",
      description: "Build batch workflows",
      positions_available: 1,
      stage: "published",
    };
    const record = {
      id: randomUUID(),
      stage: "applied",
      title: job.title,
      row_version: 1,
      submitted_at: previewData.snapshot_at,
    };
    let published = false,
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
      if (u.pathname === "/api/v1/candidates/me") {
        assert.equal(req.headers()["x-tenant-id"], undefined);
        return send({
          full_name: "Demo Candidate",
          headline: "Engineer",
          summary: "",
        });
      }
      if (req.headers()["x-tenant-id"] !== tenant) return send({}, 403);
      const path = u.pathname.slice("/api/v1".length);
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
        assert.equal(data.positions, 1);
        job.id = data.posting_id;
        published = true;
        return send({ id: job.id, public_id: "JOB-TEST" }, 201);
      }
      if (path === "/analytics/overview") return send(previewData);
      if (path === "/jobs" || path === "/recruiter/jobs") return send([job]);
      if (path === "/jobs/" + job.id) return send(job);
      if (path === "/jobs/" + job.id + "/applications") {
        assert.deepEqual(req.postDataJSON(), { cover_note: "My portfolio" });
        sent = true;
        return send(record, 201);
      }
      if (
        path === "/applications/me" ||
        path === "/recruiter/jobs/" + job.id + "/applications"
      )
        return send(sent ? [record] : []);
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
    async function login(role) {
      console.log("Testing", role);
      await p.goto(origin + "/login", { timeout: 90000 });
      await p.getByRole("button", { name: role, exact: true }).click();
      await p.locator(".enter").click();
      await p.waitForURL((u) => u.origin === origin && u.pathname === "/");
      await p
        .locator(".titleline, .entryForm [role=status]:not(:empty)")
        .first()
        .waitFor();
      if (await p.locator(".entryForm").count())
        throw Error("Fixture sign-in failed");
    }
    await login("Workspace admin");
    await p.getByLabel("Workspace ID", { exact: true }).fill(tenant);
    await p.getByText("Load workspace", { exact: true }).click();
    await p.getByText("Publish a job and assign a recruiter").click();
    await p.getByLabel("Job title", { exact: true }).fill(job.title);
    await p.getByLabel("Job description").fill(job.description);
    await p.getByLabel("Company and recruiter").selectOption(member);
    await p.locator('input[name="city"]').fill("Bengaluru");
    await p.getByText("Publish and assign", { exact: true }).click();
    await p.getByText(/Published · JOB-TEST/).waitFor();
    assert.ok(published);
    await login("Candidate");
    await p.getByLabel("Employer workspace ID").fill(tenant);
    await p.getByText("Open jobs", { exact: true }).click();
    await p.getByText(/View job/).click();
    await p.getByLabel(/Cover note/).fill("My portfolio");
    await p.getByText("Submit application").click();
    await p.getByText("Application submitted.").waitFor();
    await p.getByText("Withdraw", { exact: true }).waitFor();
    assert.ok(sent);
    await p.getByText("My profile", { exact: true }).click();
    await p.getByLabel("Full name").waitFor();
    await p.getByText("Save profile", { exact: true }).click();
    await p.getByText("Profile saved.").waitFor();
    await login("Recruiter");
    await p.getByLabel("Workspace ID", { exact: true }).fill(tenant);
    await p.getByText("Load workspace", { exact: true }).click();
    await p.getByText(/Review applications/).click();
    const update = async () => {
      await p.getByLabel("Next stage").selectOption("screening");
      await p.getByText("Update", { exact: true }).click();
    };
    denied = true;
    await update();
    await p.getByText(/record changed or the action/).waitFor();
    await p.locator(".workbench").getByText("Refresh", { exact: true }).click();
    denied = false;
    await update();
    await p
      .locator(".workbench article b")
      .filter({ hasText: "screening" })
      .waitFor();
    assert.equal(record.row_version, 2);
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
