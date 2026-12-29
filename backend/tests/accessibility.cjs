// Run only against the staged website with synthetic or public content.
const { chromium } = require("playwright");
const axe = require("axe-core");
const assert = require("node:assert/strict");
const origin = new URL(process.env.TEST_ORIGIN);
assert.equal(origin.hostname, "127.0.0.1");
const tags = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"];

async function run() {
  const browser = await chromium.launch({ channel: "chrome" });
  const failures = [];
  let checks = 0;
  try {
    for (const width of [1280, 390, 320]) {
      const page = await browser.newPage({
        viewport: { width, height: 900 },
        reducedMotion: "reduce",
      });
      // Install locally before navigation. No CDN or external audit service.
      await page.addInitScript({ content: axe.source });
      async function inspect(name) {
        const issues = await page.evaluate(async (tags) => {
          const result = await window.axe.run({
            runOnly: { type: "tag", values: tags },
            resultTypes: ["violations"],
          });
          return result.violations.map((v) => ({
            rule: v.id,
            count: v.nodes.length,
            example: v.nodes[0].target,
            reason: v.nodes[0].failureSummary,
          }));
        }, tags);
        for (const issue of issues) failures.push({ name, width, ...issue });
        if (
          await page.evaluate(
            () => document.documentElement.scrollWidth > innerWidth,
          )
        )
          failures.push({ name, width, rule: "horizontal page overflow" });
        checks++;
      }
      for (const path of [
        "/",
        "/simulation",
        "/benchmark",
        "/studio",
        "/insights",
        "/evidence",
        "/login",
      ]) {
        const response = await page.goto(new URL(path, origin).href, {
          waitUntil: "networkidle",
        });
        assert.equal(response.status(), 200);
        await inspect(path);
        if (path === "/") {
          const months = page.locator(".marketBars button");
          assert.equal(await months.count(), 13);
          await months.first().focus();
          for (let month = 0; month < 13; month++) {
            if (month) await page.keyboard.press("Tab");
            const visible = await months.nth(month).evaluate((button) => {
              const box = button.getBoundingClientRect();
              const frame = button
                .closest(".marketScroll")
                .getBoundingClientRect();
              return (
                document.activeElement === button &&
                box.left >= frame.left - 1 &&
                box.right <= frame.right + 1
              );
            });
            assert.ok(visible, "Clipped month " + month + " at " + width);
          }
        }
      }
      const choices = page.locator(".roleList button");
      assert.equal(await choices.count(), 10);
      for (let i = 0; i < 10; i++) {
        const choice = choices.nth(i);
        await choice.focus();
        await page.keyboard.press("Space");
        await choice.and(page.locator('[aria-pressed="true"]')).waitFor();
        const role = await page.locator(".entryForm h2").innerText();
        const enter = page.getByRole("button", {
          name: /Open sample workspace/,
        });
        await enter.focus();
        await page.keyboard.press("Enter");
        await page.locator(".desk h1").waitFor();
        await inspect(role);
        await page
          .getByRole("button", { name: "Sign out", exact: true })
          .press("Enter");
        await choices.first().waitFor();
      }
      await page.close();
    }
  } finally {
    await browser.close();
  }
  console.log(
    checks,
    "browser accessibility checks with axe-core",
    axe.version,
  );
  if (failures.length) {
    console.error(failures);
    process.exitCode = 1;
  }
}
run().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
