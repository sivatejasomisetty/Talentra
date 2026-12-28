const { chromium } = require("playwright");
const assert = require("node:assert/strict");
const fs = require("node:fs/promises");
const metrics = require("../../frontend/app/insights/catalog.json");
const { metrics: plan } = require("../../frontend/app/evidence/decisions.json");
(async () => {
  const b = await chromium.launch({ channel: "chrome" });
  try {
    const p = await b.newPage();
    const errors = [];
    p.on("pageerror", (e) => errors.push(e.message));
    p.setDefaultTimeout(6000);
    await p.goto(
      new URL("/insights", process.env.TEST_ORIGIN || "http://127.0.0.1:3175")
        .href,
      { waitUntil: "networkidle" },
    );
    const list = p.locator(".roster button");
    assert.equal(await list.count(), 50);
    for (const [i, r] of metrics.entries()) {
      await list.nth(i).click();
      await p.getByRole("heading", { name: r.name, exact: true }).waitFor();
      const expected = plan.find((item) => Number(item.id) === r.id);
      const differs =
        expected.name !== r.name || expected.formula !== r.formula;
      const definitions = p.locator(".metricDefinitions dd");
      assert.deepEqual(
        await definitions.allTextContents(),
        differs
          ? [
              expected.name + " · " + expected.formula,
              r.name + " · " + r.formula,
            ]
          : [],
      );
      assert.doesNotMatch(
        await p.locator(".analysisDetail").innerText(),
        /NaN|undefined|Infinity/,
      );
    }
    await p.locator(".probes button").first().hover();
    assert.match(await p.locator(".trendMeta strong").textContent(), /vs/);
    await p
      .locator(".impact button")
      .filter({ hasText: /^Financial/ })
      .click();
    assert.equal(await list.count(), 8);
    const dl = p.waitForEvent("download");
    await p.getByText("Export CSV", { exact: false }).click();
    const csv = await fs.readFile(await (await dl).path(), "utf8");
    assert.equal(csv.trim().split("\n").length, 9);
    await p.getByLabel("Find metric").fill("unmatched");
    assert.equal(await list.count(), 0);
    const reset = () => p.getByRole("button", { name: "Reset" }).click();
    await reset();
    await p.getByLabel("Perspective").selectOption("Recruiter");
    assert.equal(
      await list.count(),
      metrics.filter((m) => m.roles.includes("Recruiter")).length,
    );
    await p.getByLabel("Sort metrics").selectOption("name");
    await p.getByLabel("Reporting range").selectOption("custom");
    await p.locator("input[type=date]").first().fill("");
    assert.equal(await list.count(), 0);
    await reset();
    for (const width of [360, 390, 768, 1100, 1440]) {
      await p.setViewportSize({ width, height: 900 });
      assert.equal(
        await p.evaluate(() => document.documentElement.scrollWidth),
        width,
      );
      assert.ok((await p.locator(".trendCanvas").boundingBox()).height > 85);
    }
    assert.deepEqual(errors, []);
    await p.goto(new URL("/insights?metric=11", p.url()).href, {
      waitUntil: "networkidle",
    });
    const age = p.getByRole("region", { name: "Open job age" });
    await age.getByText(/older than 30 days/).waitFor();
    assert.equal(await age.locator(".ageLine[data-older=true]").count(), 3);
    await age.getByLabel("Open longer than").selectOption("60");
    assert.equal(await age.locator(".ageLine[data-older=true]").count(), 2);
    for (const width of [1440, 390, 320]) {
      await p.setViewportSize({ width, height: 930 });
      assert.equal(
        await age.evaluate((el) => el.scrollWidth <= el.clientWidth),
        true,
      );
      await age.screenshot({
        path: require("node:path").join(
          require("node:os").tmpdir(),
          "talentra-age-" + width + ".png",
        ),
      });
    }
    assert.deepEqual(errors, []);
    console.log(
      "50 details, prior trends, filters, CSV, dates and five viewport sizes passed",
    );
  } finally {
    await b.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
