// TC-ENTRY, TC-MKT and TC-DEMO. Run against both deployment modes.
const assert = require("node:assert/strict");
const { chromium } = require("playwright");
const path = require("node:path");
const os = require("node:os");
const origin = process.env.TEST_ORIGIN;
const privateSite = process.env.TEST_PRIVATE === "1";
async function run() {
  const browser = await chromium.launch({ channel: "chrome" });
  try {
    const page = await browser.newPage({
      viewport: { width: 1440, height: 1024 },
    });
    page.setDefaultTimeout(10000);
    const unexpected = [];
    // This journey checks an unavailable provider. hiring.cjs exercises a
    // successful callback, membership selection and the authenticated API.
    if (privateSite)
      await page.route("**/auth/browser", (route) =>
        route.fulfill({ status: 503 }),
      );
    page.on("pageerror", (e) => unexpected.push(e.message));
    page.on("request", (request) => {
      const u = new URL(request.url());
      if (u.origin !== origin || u.pathname.startsWith("/api/"))
        unexpected.push(u.pathname);
    });
    await page.goto(origin, { waitUntil: "networkidle" });
    const chart = page.getByRole("region", { name: "India hiring activity" });
    await chart.getByText("3,091", { exact: true }).waitFor();
    await page.screenshot({
      path: path.join(os.tmpdir(), "talentra-home.png"),
    });
    await chart.getByLabel("Industry").selectOption("Hardware");
    await chart.getByText("489", { exact: true }).waitFor();
    assert.match(await chart.innerText(), /24\.4%/);
    const bars = chart
      .getByRole("group", { name: "Monthly index" })
      .getByRole("button");
    assert.equal(await bars.count(), 13);
    await bars.first().focus();
    await page.keyboard.press("Enter");
    await chart.getByText("647", { exact: true }).waitFor();
    await page.keyboard.press("Tab");
    await page.keyboard.press("Space");
    await chart.getByText("689", { exact: true }).waitFor();
    await page.getByRole("button", { name: /Consumer durables/ }).click();
    await chart.getByText("1,069", { exact: true }).waitFor();
    assert.equal(
      await chart
        .getByLabel("Industry")
        .evaluate((el) => el === document.activeElement),
      true,
    );
    assert.match(await chart.innerText(), /\+13\.7%/);
    const industries = page.getByRole("region", {
      name: "Industry comparison",
    });
    const period = industries.getByRole("group", { name: "Industry period" });
    await industries.getByText("1 of 8 rose").waitFor();
    await industries
      .getByRole("button", { name: /Banking and finance.*-6\.2%/ })
      .waitFor();
    await period.getByRole("button", { name: "Oct–Nov" }).click();
    await industries.getByText("3 of 8 rose").waitFor();
    await industries
      .getByRole("button", { name: /Banking and finance.*\+4%/ })
      .click();
    const detail = industries.locator(".industryDetail");
    await detail.getByText("3,262 → 3,392.5").waitFor();
    await detail.getByText(/direction changes/).waitFor();
    await page.evaluate(() => {
      Object.defineProperty(navigator, "clipboard", {
        value: {
          writeText: async (url) => {
            window.industryLink = url;
          },
        },
      });
    });
    await industries.getByRole("button", { name: /Copy view link/ }).click();
    await industries.getByRole("button", { name: /Link copied/ }).waitFor();
    const industryLink = await page.evaluate(() => window.industryLink);
    assert.equal(
      industryLink,
      origin + "/?industry=Banking+and+finance&period=oct-nov#industries",
    );
    await page.goto(industryLink, { waitUntil: "networkidle" });
    await detail.getByText("3,262 → 3,392.5").waitFor();
    await period
      .getByRole("button", { name: "Oct–Nov", pressed: true })
      .waitFor();
    await industries.getByRole("button", { name: /Software.*-4\.9%/ }).click();
    await detail.getByText("3,266 → 3,105").waitFor();
    await chart.getByText("3,091", { exact: true }).waitFor();
    assert.equal(await detail.getByText(/direction changes/).count(), 0);
    await period.getByRole("button", { name: "November" }).click();
    await industries
      .getByRole("button", { name: /Software.*-13\.3%/ })
      .waitFor();
    const cities = page.getByRole("region", { name: "City comparison" });
    const base = cities.getByLabel("Base location");
    const peer = cities.getByLabel("Comparison location");
    const dots = cities.locator(".locationDots button");
    assert.equal(await dots.count(), 63);
    assert.deepEqual(
      await cities.locator(".locationChoice strong").allTextContents(),
      ["+2.5%", "+5.5%"],
    );
    assert.match(await cities.innerText(), /3\.1 percentage points/);
    await cities.getByRole("button", { name: /^Nellore,/ }).click();
    assert.equal(await peer.inputValue(), "Nellore");
    await page.keyboard.press("Home");
    await page.keyboard.press("Enter");
    assert.equal(await peer.inputValue(), "Hubli");
    assert.equal(
      await cities.locator(".locationChoice strong").last().innerText(),
      "-19.9%",
    );
    await base.selectOption("Hubli");
    assert.equal(await peer.inputValue(), "Bengaluru");
    await page.evaluate(() => {
      Object.defineProperty(navigator, "clipboard", {
        value: {
          writeText: async (url) => {
            window.copiedPair = url;
          },
        },
      });
    });
    await cities.getByRole("button", { name: /Copy view link/ }).click();
    await cities.getByRole("button", { name: /Link copied/ }).waitFor();
    const shared = await page.evaluate(() => window.copiedPair);
    assert.equal(shared, origin + "/?base=Hubli&peer=Bengaluru#cities");
    await page.goto(shared, { waitUntil: "networkidle" });
    assert.equal(await base.inputValue(), "Hubli");
    assert.equal(await peer.inputValue(), "Bengaluru");
    const trends = page.getByRole("region", {
      name: "Compare industry trends",
    });
    const firstIndustry = trends.getByLabel("First industry");
    const secondIndustry = trends.getByLabel("Second industry");
    const slider = trends.getByLabel("Compare through month");
    const rates = trends.locator(".trendChoice strong");
    assert.equal(await firstIndustry.locator("option").count(), 52);
    assert.deepEqual(await rates.allTextContents(), ["-13.3%", "-24.4%"]);
    await firstIndustry.selectOption("Recruitment");
    assert.equal(await secondIndustry.inputValue(), "Hardware");
    assert.equal(
      await secondIndustry.locator("option:disabled").innerText(),
      "Recruitment",
    );
    await slider.focus();
    await page.keyboard.press("Home");
    assert.deepEqual(await rates.allTextContents(), ["0.0%", "0.0%"]);
    await page.keyboard.press("ArrowRight");
    assert.equal(await rates.first().textContent(), "+28.6%");
    await page.evaluate(() =>
      Object.defineProperty(navigator, "clipboard", {
        value: {
          writeText: async (url) => {
            window.trendLink = url;
          },
        },
      }),
    );
    await trends.getByRole("button", { name: /Copy view link/ }).click();
    await trends.getByRole("button", { name: /Link copied/ }).waitFor();
    const trendLink = await page.evaluate(() => window.trendLink);
    assert.equal(
      trendLink,
      origin + "/?compare=Recruitment&compare=Hardware&asOf=Dec+2025#trends",
    );
    await page.goto(trendLink, { waitUntil: "networkidle" });
    assert.equal(await firstIndustry.inputValue(), "Recruitment");
    assert.equal(await slider.inputValue(), "1");
    assert.equal(await rates.first().textContent(), "+28.6%");
    await firstIndustry.selectOption("Software");
    const from = trends.getByRole("combobox", { name: "From" });
    const through = trends.getByRole("combobox", { name: "Through" });
    await from.selectOption({ label: "Oct 2026" });
    assert.equal(await through.inputValue(), "12");
    assert.equal(await slider.getAttribute("min"), "11");
    assert.deepEqual(await rates.allTextContents(), ["-0.9%", "+0.4%"]);
    await trends.getByText("1.3 pp", { exact: true }).waitFor();
    await trends.getByText("3,119 → 3,091 points").waitFor();
    const downloading = page.waitForEvent("download");
    await trends
      .getByRole("button", { name: /Export selected months/ })
      .click();
    const file = await downloading;
    const csv = await require("node:fs/promises").readFile(
      await file.path(),
      "utf8",
    );
    assert.equal(csv.split("\r\n").length, 5);
    assert.ok(csv.includes('"Software","Oct 2026","3119","Nov 2026","3091"'));
    assert.ok(csv.includes('"Hardware","Oct 2026","487","Nov 2026","489"'));
    assert.ok(csv.includes(".pdf#page=8"));
    await page.evaluate(() =>
      Object.defineProperty(navigator, "clipboard", {
        value: {
          writeText: async (url) => {
            window.periodLink = url;
          },
        },
      }),
    );
    await trends.getByRole("button", { name: /Copy view link/ }).click();
    await trends.getByRole("button", { name: /Link copied/ }).waitFor();
    const periodLink = await page.evaluate(() => window.periodLink);
    assert.equal(
      periodLink,
      origin +
        "/?compare=Software&compare=Hardware&asOf=Nov+2026&from=Oct+2026#trends",
    );
    await page.goto(periodLink, { waitUntil: "networkidle" });
    assert.equal(await from.inputValue(), "11");
    await through.selectOption({ label: "Oct 2026" });
    assert.deepEqual(await rates.allTextContents(), ["0.0%", "0.0%"]);
    await trends.getByText("Baseline", { exact: true }).waitFor();
    await firstIndustry.selectOption("Legal");
    await from.selectOption("4");
    await through.selectOption("9");
    assert.equal(await rates.first().textContent(), "-0.02%");
    await through.selectOption("11");
    await from.selectOption("0");
    await firstIndustry.selectOption("Water Treatment / Waste Management");
    for (const width of [320, 390, 1280]) {
      await page.setViewportSize({ width, height: 940 });
      assert.ok(
        await trends.evaluate((el) => el.scrollWidth <= el.clientWidth),
      );
      await trends.screenshot({
        path: path.join(os.tmpdir(), "talentra-trends-" + width + ".png"),
      });
    }
    await page.goto(
      origin + "/?compare=Retail&compare=Retail&asOf=Dec+2025#trends",
      { waitUntil: "networkidle" },
    );
    assert.equal(await firstIndustry.inputValue(), "Software");
    assert.equal(await slider.inputValue(), "12");
    await page.goto(origin, { waitUntil: "networkidle" });
    for (const width of [320, 360, 390, 768, 1050, 1440]) {
      await page.setViewportSize({ width, height: 930 });
      assert.equal(
        await page.evaluate(() => document.documentElement.scrollWidth),
        width,
      );
      await cities.locator(".locationDots").scrollIntoViewIfNeeded();
      await page.waitForFunction(() => {
        const buttons = document.querySelectorAll(".locationDots button");
        return [...buttons].every((button) => {
          const { x, y, width, height } = button.getBoundingClientRect();
          return (
            width >= 24 &&
            height >= 24 &&
            x >= 0 &&
            x + width <= window.innerWidth &&
            (y < 0 ||
              y + height > window.innerHeight ||
              document.elementFromPoint(x + width / 2, y + height / 2) ===
                button)
          );
        });
      });
      if (width === 390) {
        await page.evaluate(() =>
          window.scrollTo({ top: 0, behavior: "instant" }),
        );
        await page.screenshot({
          path: path.join(os.tmpdir(), "talentra-home-phone.png"),
        });
      }
      if (width === 390 || width === 1440)
        await cities.screenshot({
          path: path.join(os.tmpdir(), "talentra-cities-" + width + ".png"),
        });
    }
    const paths = page
      .getByRole("navigation", { name: "Workspaces" })
      .getByRole("link");
    assert.equal(await paths.count(), 10);
    assert.doesNotMatch(
      await page.locator("main").innerText(),
      /3,100,000|3\.1M|NaN|Infinity/,
    );
    assert.deepEqual(unexpected, []);
    const analytics = page.locator('footer a[href="/insights"]');
    assert.match(
      await analytics.innerText(),
      privateSite ? /Workspace analytics/ : /synthetic/i,
    );
    await analytics.click();
    if (privateSite) {
      await page.getByText(/Sign-in unavailable/).waitFor();
      assert.equal(await page.locator(".enter").isDisabled(), true);
      assert.equal(
        await page.locator(".roster, .analysisDetail, .feature").count(),
        0,
      );
      assert.doesNotMatch(
        await page.locator("main").innerText(),
        /Synthetic example|Hiring simulation/,
      );
    } else {
      await page.getByText(/Synthetic example/).waitFor();
      assert.equal(await page.locator(".roster button").count(), 50);
      assert.equal(await page.locator(".enter").count(), 0);
    }
    await page.goto(origin, { waitUntil: "networkidle" });
    for (let i = 0; i < 10; i++) {
      const link = paths.nth(i);
      const linkGroup = await link.evaluate(
        (el) => el.parentElement.querySelector("h3").textContent,
      );
      const name = await link
        .locator("strong")
        .evaluate((el) => el.firstChild.textContent.trim());
      await link.click();
      await page
        .getByRole("button", { name, exact: true })
        .and(page.locator('[aria-pressed="true"]'))
        .waitFor();
      await page
        .getByText(privateSite ? "Workspace sign-in" : "Synthetic demo", {
          exact: true,
        })
        .waitFor();
      if (privateSite) {
        await page.getByText(/Sign-in unavailable/).waitFor();
        assert.equal(await page.locator(".enter").isDisabled(), true);
        assert.equal(await page.locator(".feature").count(), 0);
      }
      const selected = page.locator('.roleList [aria-pressed="true"]');
      assert.equal(
        await selected.evaluate(
          (el) => el.closest("fieldset").querySelector("legend").textContent,
        ),
        linkGroup,
      );
      assert.equal(await page.locator(".entryForm input").count(), 0);
      if (!privateSite) {
        await page
          .getByRole("button", {
            name: /Open sample workspace/,
            disabled: false,
          })
          .waitFor();
        assert.match(
          await page.locator(".rolePreview strong").innerText(),
          /Interactive demo|Sample report/i,
        );
      }
      await page.locator(".wordmark").click();
      await chart.waitFor();
    }
    if (!privateSite) {
      await page.locator('a[href="/simulation"]').first().click();
      await page.getByText("Hiring simulation", { exact: true }).waitFor();
      const trend = page.getByRole("region", {
        name: "Joined share by submission month",
      });
      const months = trend.locator(".outcomeGraph button");
      await months.first().waitFor();
      const count = await months.count();
      assert.ok(count >= 12 && count <= 13);
      const rate = trend.locator(".outcomeRate");
      const totalShare = await rate.innerText();
      const sources = page.getByRole("region", { name: "Source outcomes" });
      await sources.getByText(totalShare, { exact: true }).first().waitFor();
      const lines = sources.locator(".sourceLine");
      const firstRate = await lines.first().locator("strong").innerText();
      const joinedFilter = page
        .locator(".slice")
        .filter({ hasText: /joined/i });
      await joinedFilter.click();
      assert.equal(
        await lines.first().locator("strong").innerText(),
        firstRate,
      );
      assert.equal(await rate.innerText(), totalShare);
      await joinedFilter.click();
      await lines.first().click();
      assert.equal(await rate.innerText(), firstRate);
      await lines.first().click();
      await sources.getByLabel("Source measure").selectOption("share");
      const shares = await lines.locator("strong").allInnerTexts();
      assert.ok(
        Math.abs(shares.reduce((sum, v) => sum + parseFloat(v), 0) - 100) <
          0.01 * shares.length,
      );
      await sources.getByLabel("Source measure").selectOption("rate");
      assert.equal(
        await page.evaluate(
          () => document.documentElement.scrollWidth <= innerWidth,
        ),
        true,
      );
      assert.ok(
        (await page.getByTestId("joined-rate").innerText()).startsWith(
          totalShare,
        ),
      );
      await months.nth(2).focus();
      await page.keyboard.press("Enter");
      assert.equal(await months.nth(2).getAttribute("aria-pressed"), "true");
      assert.ok(
        (await page.getByTestId("joined-rate").innerText()).startsWith(
          await rate.innerText(),
        ),
      );
      if (page.viewportSize().width <= 540)
        await trend.getByLabel("Inspect submission month").selectOption("");
      else await trend.getByRole("button", { name: "Show all months" }).click();
      assert.equal(await rate.innerText(), totalShare);
      await page.getByText("View database benchmark", { exact: false }).click();
      await page.getByText("Synthetic benchmark", { exact: true }).waitFor();
      await page.goto(origin + "/?days=30&unknown=ignore&month=2026-01");
      await page.waitForURL(origin + "/simulation?days=30&month=2026-01");
      await page.waitForFunction(
        () =>
          document.querySelector('[aria-label="Submission dates"]')?.value ===
          "30",
      );
      assert.ok((await months.count()) <= 3);
      await trend.getByText("All months shown").waitFor();
      assert.ok(
        (await page.getByTestId("joined-rate").innerText()).startsWith(
          await rate.innerText(),
        ),
      );
      assert.equal(
        await page.evaluate(
          () => document.documentElement.scrollWidth > innerWidth,
        ),
        false,
      );
    }
    assert.deepEqual(unexpected, []);
    assert.equal(await page.locator("main").count(), 1);
    console.log(
      "Market, ten role entry points and home layouts passed",
      privateSite ? "private" : "public",
    );
  } finally {
    await browser.close();
  }
}
run().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
