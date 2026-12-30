// Exercise linked public role samples without API access.
const { chromium } = require("playwright");
const assert = require("node:assert/strict");
(async () => {
  const browser = await chromium.launch({ channel: "chrome" });
  try {
    const page = await browser.newPage({
      viewport: { width: 390, height: 880 },
    });
    const port = Number(process.env.TALENTRA_TEST_PORT);
    assert.ok(Number.isInteger(port) && port > 0 && port <= 65535);
    const requests = [],
      errors = [];
    page.on("pageerror", (e) => errors.push(e.name));
    page.on("request", (r) => {
      if (new URL(r.url()).pathname.startsWith("/api/"))
        requests.push(r.method());
    });
    page.setDefaultTimeout(15000);
    await page.goto("http://127.0.0.1:" + port + "/login", { timeout: 90000 });
    const click = (name) =>
      page.getByRole("button", { name, exact: true }).click();
    const open = async () => {
      await page.getByRole("button", { name: /Open sample workspace/ }).click();
    };
    const report = async (students, joined) => {
      await click("Switch to Placement officer sample →");
      await open();
      await page.getByRole("region", { name: "Placement report" }).waitFor();
      await page
        .getByText(
          new RegExp("Of " + students + " students sharing applications"),
        )
        .waitFor();
      assert.equal(await page.locator("#headline").innerText(), String(joined));
      assert.ok(
        await page.evaluate(
          () => document.documentElement.scrollWidth <= innerWidth,
        ),
      );
    };
    await click("Student");
    await open();
    await click("Share sample application");
    await report(7, 3);
    await click("Switch to Student sample →");
    await open();
    await click("Revoke sample access");
    await report(6, 2);
    await page.setViewportSize({ width: 1440, height: 960 });
    await page.getByLabel("Drive status").selectOption("Open");
    await page.getByText("1 of 2 drives").waitFor();
    assert.equal(await page.getByText("Business operations").count(), 0);
    await click("Sign out");
    await click("Gig worker");
    await open();
    const event = page.getByRole("listitem", { name: "Event support" });
    const stock = page.getByRole("listitem", { name: "Inventory check" });
    const closing = page.getByRole("listitem", { name: "Closing crew" });
    await stock.getByText("Overlaps Event support by 1 h").waitFor();
    await page.getByText("4 hours reserved.", { exact: true }).waitFor();
    const acceptance = page.getByRole("region", { name: "Gig acceptance" });
    await acceptance.getByText(/1 of 1 application$/).waitFor();
    await click("USD");
    await page.getByText("USD 0.00", { exact: true }).waitFor();
    await click("Request cancellation");
    await page.setViewportSize({ width: 360, height: 810 });
    const currencyButtons = page
      .getByRole("group", { name: "Earnings currency" })
      .getByRole("button");
    assert.equal(
      await currencyButtons.evaluateAll(
        (buttons) => new Set(buttons.map((b) => b.offsetTop)).size,
      ),
      1,
    );
    assert.ok(
      await page.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    await event.getByText("Cancellation pending").waitFor();
    await acceptance.getByText(/0 of 1 assignment$/).waitFor();
    assert.equal(await stock.getByRole("button").count(), 0);
    await click("Confirm cancellation");
    await acceptance.getByText(/1 of 1 assignment$/).waitFor();
    await stock.getByText("Apply for shift").click();
    await closing.getByText("Apply for shift").click();
    await acceptance.getByText(/1 of 3 applications$/).waitFor();
    await acceptance.locator("summary").click();
    await acceptance.getByText("Accepted, then cancelled").waitFor();
    assert.equal(await acceptance.getByText("Earlier booking").count(), 0);
    await click("Switch to Employer admin sample →");
    await open();
    const capacity = page.getByRole("region", { name: "Posting capacity" });
    await acceptance.getByText(/2 of 4 applications$/).waitFor();
    await acceptance.locator("summary").click();
    await acceptance.getByText("Earlier booking").waitFor();
    await capacity.getByText("4 of 6", { exact: true }).waitFor();
    await capacity.getByText("214", { exact: true }).waitFor();
    for (const width of [320, 390, 768, 1366]) {
      await page.setViewportSize({ width, height: 810 });
      assert.ok(
        await page.evaluate(
          () => document.documentElement.scrollWidth <= innerWidth,
        ),
      );
    }
    await page.setViewportSize({ width: 360, height: 810 });
    await page.getByText("25.0% reserved").waitFor();
    await stock.getByText("Assign worker").click();
    await acceptance.getByText(/3 of 4 applications$/).waitFor();
    await page.getByText("50.0% reserved").waitFor();
    await closing.getByText("Worker unavailable").waitFor();
    assert.equal(await closing.getByText("Assign worker").count(), 0);
    await closing.getByText("Reject").click();
    await click("Switch to Gig worker sample →");
    await open();
    await page.getByText("2 hours reserved.", { exact: true }).waitFor();
    await closing.getByText("Rejected").waitFor();
    await acceptance.getByText(/2 of 3 applications$/).waitFor();
    await click("Sign out");
    await open();
    await page.getByText("4 hours reserved.", { exact: true }).waitFor();
    await click("Sign out");
    page.on("dialog", (dialog) => dialog.accept());
    await click("Recruiter");
    await open();
    await page.getByText("128 visible applications").waitFor();
    await click("Hiring speed");
    const speed = page.getByRole("region", { name: "Hiring speed" });
    await speed.getByText("1 of 1 posting", { exact: true }).waitFor();
    await speed.getByText("18.5 days", { exact: true }).waitFor();
    await click("Day 14");
    await speed.getByText("1 of 2 postings", { exact: true }).waitFor();
    for (const width of [320, 360, 390, 768, 1440]) {
      await page.setViewportSize({ width, height: 900 });
      assert.equal(
        await page.evaluate(() => document.documentElement.scrollWidth),
        width,
      );
    }
    await page.setViewportSize({ width: 360, height: 810 });
    await click("Day 7");
    await speed.getByText("0 of 2 postings", { exact: true }).waitFor();
    await click("Day 60");
    await speed.getByText(/No postings have reached day 60/).waitFor();
    await click("Frontend engineer");
    await click("Next");
    await page.getByText(/Page 2 of 6/).waitFor();
    await click("Data analyst");
    await page.getByText("86 visible applications").waitFor();
    await click("Frontend engineer");
    const queue = page.getByRole("region", {
      name: "Visible applications by current stage",
    });
    await queue.getByRole("button", { name: /interview.*9/i }).click();
    await page.getByLabel("Next stage for FE-001").selectOption("offered");
    await page
      .getByRole("article", { name: "FE-001" })
      .getByText("Update")
      .click();
    await page.getByText("FE-001 moved to offered.").waitFor();
    await queue.getByText(/8 matching.*interview/i).waitFor();
    await click("Switch to Candidate sample →");
    await open();
    await page
      .getByRole("article", { name: "My Frontend engineer application" })
      .getByText("offered")
      .waitFor();
    assert.equal(
      await page.getByLabel("Sample hiring").locator("select").count(),
      0,
    );
    await click("Withdraw application");
    await click("Switch to Recruiter sample →");
    await open();
    await queue.getByRole("button", { name: /withdrawn.*6/i }).click();
    const withdrawn = page.getByRole("article", { name: "FE-001" });
    await withdrawn.getByText("withdrawn").waitFor();
    assert.equal(await withdrawn.locator("select").count(), 0);
    assert.ok(
      await page.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    await queue.getByRole("button", { name: /offered.*5/i }).click();
    await page.getByLabel("Next stage for FE-076").selectOption("joined");
    await page
      .getByRole("article", { name: "FE-076" })
      .getByText("Update")
      .click();
    await page.getByText("FE-076 moved to joined.").waitFor();
    await click("See employer capacity →");
    await open();
    await capacity.getByText("5 of 6", { exact: true }).waitFor();
    await click("Gaps only");
    assert.equal(await capacity.locator("article").count(), 1);
    await capacity.getByText("Data analyst", { exact: true }).waitFor();
    await click("Review as recruiter →");
    await open();
    await click("Sign out");
    await open();
    await queue.getByRole("button", { name: /interview.*9/i }).waitFor();
    await click("Sign out");
    await click("Workspace admin");
    await open();
    const seats = page.getByRole("region", { name: "Licence seat usage" });
    await seats.getByText("73.33%", { exact: true }).waitFor();
    await seats.getByText("7", { exact: true }).waitFor();
    for (let i = 0; i < 3; i++) await click("Assign sample seat");
    assert.ok(
      await page
        .getByRole("button", { name: "Assign sample seat" })
        .isDisabled(),
    );
    await seats.getByText("83.33%", { exact: true }).waitFor();
    await click("Needs review (1)");
    await seats.getByText("Sourcing plan").waitFor();
    assert.equal(await seats.getByText("Team plan").count(), 0);
    await click("Review as billing admin →");
    await open();
    await seats
      .getByText("25 of 30 active seats allocated", { exact: false })
      .waitFor();
    const net = page.getByRole("region", { name: "Net collections" });
    await net.getByText("INR 12,250.00", { exact: true }).waitFor();
    await net.getByText("2.00%").waitFor();
    await click("Simulate ₹500 refund");
    await net.getByText("INR 11,750.00", { exact: true }).waitFor();
    await net.getByText("6.00%").waitFor();
    await click("USD");
    await net.getByText("USD 140.00", { exact: true }).waitFor();
    await net.getByText("0.00%").waitFor();
    await click("INR");
    await click("Reset sample refund");
    await net.getByText("INR 12,250.00", { exact: true }).waitFor();
    await click("Sign out");
    await click("Workspace admin");
    await open();
    await seats.getByText("73.33%", { exact: true }).waitFor();
    await click("Sign out");
    assert.deepEqual(errors, []);
    assert.deepEqual(requests, []);
    console.log(
      "Placement consent, gig scheduling and linked recruiter and candidate samples passed without API traffic",
    );
  } finally {
    await browser.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
