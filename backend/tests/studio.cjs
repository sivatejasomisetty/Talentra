const { chromium } = require("playwright");
const assert = require("node:assert/strict");
const fs = require("node:fs/promises");
(async () => {
  const b = await chromium.launch({ channel: "chrome" });
  try {
    const p = await b.newPage({ viewport: { width: 1400, height: 900 } });
    p.setDefaultTimeout(6000);
    const errors = [];
    p.on("pageerror", (e) => errors.push(e.message));
    const origin = process.env.TEST_ORIGIN || "http://127.0.0.1:3157";
    await p.goto(new URL("/benchmark", origin).href, {
      waitUntil: "networkidle",
    });
    const header = p.locator(".topbar");
    const labels = await header.locator("#tabs > *").allTextContents();
    const brand = await header.locator(".wordmark").innerHTML();
    async function sharedHeader(active) {
      assert.deepEqual(
        await header.locator("#tabs > *").allTextContents(),
        labels,
      );
      assert.equal(await header.locator(".wordmark").innerHTML(), brand);
      assert.equal(
        await header.locator('[aria-current="page"]').textContent(),
        active,
      );
      assert.equal(await p.locator("h1 em").count(), 1);
    }
    await header.getByText("Job categories", { exact: true }).click();
    await p.waitForLoadState("networkidle");
    await sharedHeader("Job categories");
    if (process.env.STUDIO_PATH)
      await p.screenshot({ path: process.env.STUDIO_PATH });
    const count = p.locator(".archiveCount");
    assert.equal(await count.textContent(), "3,100,000");
    assert.equal(await p.locator(".archiveLine button").count(), 25);
    const software = p.getByRole("button", { name: /Software · campus/ });
    await software.press("Enter");
    assert.equal(await count.textContent(), "200,000");
    await p.getByLabel("Compare counts").selectOption("joined");
    assert.equal(await count.textContent(), "10,000");
    await p.getByRole("combobox", { name: "Submission month" }).selectOption("2026-02");
    assert.equal(await count.textContent(), "685");
    const csv = p.waitForEvent("download");
    await p.getByText("Export CSV", { exact: false }).click();
    const file = await fs.readFile(await (await csv).path(), "utf8");
    assert.match(file, /V024,2026-02,Software,campus,\d+,685$/);
    await p.getByLabel("Group jobs by").selectOption("1");
    assert.equal(await p.locator(".archiveLine button").count(), 15);
    assert.equal(
      await p.locator(".archiveLine button[aria-pressed=true]").count(),
      0,
    );
    await p.getByLabel("Group jobs by").selectOption("2");
    await p.getByRole("button", { name: /Temporary · direct/ }).click();
    assert.equal(await count.textContent(), "0");
    await p.getByRole("button", { name: "Reset", exact: true }).click();
    assert.equal(await count.textContent(), "3,100,000");
    await p.setViewportSize({ width: 390, height: 820 });
    assert.equal(
      await p.evaluate(() => document.documentElement.scrollWidth),
      390,
    );
    if (process.env.STUDIO_MOBILE_PATH)
      await p.screenshot({
        path: process.env.STUDIO_MOBILE_PATH,
        fullPage: true,
      });
    await p.getByRole("link", { name: /seven-category simulation/ }).click();
    await p.locator(".catStats").waitFor();
    await p.setViewportSize({ width: 1400, height: 900 });
    const totals = () =>
      p
        .locator(".catStats strong")
        .evaluateAll((nodes) =>
          nodes
            .slice(0, 2)
            .map((n) => Number(n.textContent.replaceAll(",", ""))),
        );
    const initial = await totals();
    assert.equal(await p.locator(".catBar").count(), 7);
    const month = p.getByLabel("Submission month");
    const delta = p.locator(".catDelta");
    assert.equal(await p.locator(".catDates button").count(), 12);
    assert.match(await delta.innerText(), /Month in progress/);
    await month.selectOption({ index: 1 });
    assert.match(await delta.innerText(), /Partial first month/);
    await month.selectOption("");
    await p.getByRole("button", { name: /Hardware/ }).click();
    await p.locator(".catDates button").nth(4).click();
    assert.match(await delta.innerText(), /vs \d{4}-\d\d .*%/);
    const selected = await totals();
    assert(selected[0] < initial[0] && selected[0] >= selected[1]);
    const download = p.waitForEvent("download");
    await p.getByText("Export CSV", { exact: false }).click();
    const lines = (await fs.readFile(await (await download).path(), "utf8"))
      .trim()
      .split("\n");
    assert.equal(lines.length, 2);
    assert(lines[1].includes("Hardware"));
    assert.deepEqual(lines[1].split(",").slice(2).map(Number), selected);
    await p.getByText("Reset", { exact: true }).click();
    assert.deepEqual(await totals(), initial);
    await p.setViewportSize({ width: 390, height: 820 });
    assert.equal(
      await p.evaluate(() => document.documentElement.scrollWidth),
      390,
    );
    await p.getByText("Schema explorer", { exact: true }).click();
    await p.locator(".network").waitFor();
    await sharedHeader("Schema explorer");
    const trace = p.getByLabel("Trace a relationship");
    await p.getByRole("button", { name: "Job ownership" }).click();
    const keys = p.locator(".keyTrace li");
    assert.equal(await keys.count(), 1);
    assert.match(
      await keys.first().textContent(),
      /application \(job_requirement_id, tenant_id\).*job_requirement \(id, tenant_id\)/,
    );
    await trace.selectOption("support.faq_article");
    await p.getByText(/No foreign key path/).waitFor();
    await trace.selectOption("recruitment.application");
    await p.getByText(/already viewing/).waitFor();
    for (const label of ["Campus access", "Gig fulfilment", "Reporting"]) {
      await p.getByRole("button", { name: label }).click();
      assert.ok((await keys.count()) > 0);
      assert.equal(
        await p.evaluate(() => document.documentElement.scrollWidth),
        390,
      );
    }
    const find = p.getByLabel("Find a table or column");
    await find.fill("analytics.agg_job_source_day");
    await p.locator(".atlas aside button").click();
    await p.getByText(/View output columns/).waitFor();
    assert.equal(await trace.count(), 0);
    await find.fill("phone_country_code");
    await p
      .locator(".atlas aside button")
      .filter({ hasText: "profile.candidate_contact" })
      .click();
    await p
      .locator(".atlas section div")
      .filter({ hasText: "row_version" })
      .waitFor();
    assert.match(await p.locator(".securityState").textContent(), /enabled/);
    await p.locator(".coverage summary").click();
    for (const site of ["Naukri", "Monster", "LinkedIn"]) {
      await p.getByLabel("Platform", { exact: true }).selectOption(site);
      for (const actor of ["Candidate", "Employer"]) {
        await p.getByLabel("Profile type").selectOption(actor);
        assert.ok(await p.locator(".coverage article a").count());
      }
    }
    await p.locator(".coverage").getByText("Gaps only").click();
    await p.locator(".coverage article button").first().click();
    assert.equal(
      await p.locator(".network strong").textContent(),
      "organisation",
    );
    assert.equal(
      await p.evaluate(() => document.documentElement.scrollWidth),
      390,
    );
    await p.locator(".coverage summary").click();
    await p.locator(".network button").first().click();
    await p.getByLabel("Find a table or column").fill("audit_event");
    await p
      .locator("aside button")
      .filter({ hasText: "security.audit_event" })
      .first()
      .click();
    assert.equal(
      await p.locator(".network strong").textContent(),
      "audit_event",
    );
    assert.match(await p.locator(".securityState").textContent(), /forced/);
    assert.equal(
      await p.evaluate(() => document.documentElement.scrollWidth),
      390,
    );
    assert.deepEqual(errors, []);
    console.log("Studio passed", initial, selected);
  } finally {
    await b.close();
  }
})();
