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
    assert.equal(await stock.getByRole("button").count(), 0);
    await click("Confirm cancellation");
    await stock.getByText("Apply for shift").click();
    await closing.getByText("Apply for shift").click();
    await click("Switch to Employer admin sample →");
    await open();
    await page.getByText("25.0% reserved").waitFor();
    await stock.getByText("Assign worker").click();
    await page.getByText("50.0% reserved").waitFor();
    await closing.getByText("Worker unavailable").waitFor();
    assert.equal(await closing.getByText("Assign worker").count(), 0);
    await closing.getByText("Reject").click();
    await click("Switch to Gig worker sample →");
    await open();
    await page.getByText("2 hours reserved.", { exact: true }).waitFor();
    await closing.getByText("Rejected").waitFor();
    await click("Sign out");
    await open();
    await page.getByText("4 hours reserved.", { exact: true }).waitFor();
    await click("Sign out");
    assert.deepEqual(errors, []);
    assert.deepEqual(requests, []);
    console.log(
      "Placement sharing, gig reservations, cancellation, conflict and reset passed without API traffic",
    );
  } finally {
    await browser.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
