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
    await p.goto(
      new URL("/studio", process.env.TEST_ORIGIN || "http://127.0.0.1:3157")
        .href,
      { waitUntil: "networkidle" },
    );
    if (process.env.STUDIO_PATH)
      await p.screenshot({ path: process.env.STUDIO_PATH });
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
    await p.getByRole("button", { name: /Hardware/ }).click();
    await p.locator(".catDates button").nth(4).click();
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
