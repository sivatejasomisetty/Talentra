const { chromium } = require("playwright");
const assert = require("node:assert/strict");
(async () => {
  const b = await chromium.launch({ channel: "chrome" });
  try {
    const p = await b.newPage({
      viewport: { width: 1340, height: 940 },
      deviceScaleFactor: 0.6,
    });
    const errors = [];
    p.on("pageerror", (e) => errors.push(e.message));
    await p.goto(
      new URL("/evidence", process.env.TEST_ORIGIN || "http://127.0.0.1:3180")
        .href,
      { waitUntil: "networkidle" },
    );
    await p.screenshot({
      path: require("node:path").join(
        require("node:os").tmpdir(),
        "talentra-evidence.png",
      ),
    });
    await p.getByLabel("Heatmap measure").selectOption("4");
    await p.locator("td button").first().click();
    assert.match(
      await p.locator(".scaleCaption strong").textContent(),
      /joined/,
    );
    assert.doesNotMatch(await p.locator("main").innerText(), /NaN|Infinity/);
    for (const width of [360, 390, 768, 1101, 1280, 1440]) {
      await p.setViewportSize({ width, height: 900 });
      assert.equal(
        await p.evaluate(() => document.documentElement.scrollWidth),
        width,
      );
    }
    assert.deepEqual(errors, []);
    console.log("Evidence filters and six viewports passed");
  } finally {
    await b.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
