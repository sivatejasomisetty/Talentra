// Exercise the public, unauthenticated sample across both sides of consent.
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
    assert.deepEqual(errors, []);
    assert.deepEqual(requests, []);
    console.log(
      "Public student sharing and university report reconciled without API traffic",
    );
  } finally {
    await browser.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
