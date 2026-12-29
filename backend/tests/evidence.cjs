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
    await p.getByLabel("Job family").selectOption("Software");
    await p.getByText("Software applications", { exact: true }).waitFor();
    const sources = p.getByRole("table", {
      name: "Application sources by month",
    });
    assert.equal(await sources.locator("tbody tr").count(), 5);
    await sources.locator("td button").first().click();
    assert.match(
      await p.locator(".scaleCaption strong").textContent(),
      /joined/,
    );
    assert.doesNotMatch(await p.locator("main").innerText(), /NaN|Infinity/);
    const transfer = p.getByRole("region", { name: "Database handoff" });
    if (await p.getByText(/Local PostgreSQL capture/).count()) {
      assert.equal(await transfer.count(), 0);
    } else {
      await p.getByRole("link", { name: /Database handoff/ }).click();
      await transfer.getByText("1 – 3,100,000", { exact: true }).waitFor();
      await transfer.getByRole("button", { name: /Restore copy/ }).click();
      await transfer.getByText("V024 / V031").waitFor();
      await transfer.getByRole("button", { name: /Continue load/ }).click();
      await transfer.getByText("Batch 1 of 38").waitFor();
      const slider = transfer.getByLabel("Planned batch");
      await slider.focus();
      await p.keyboard.press("End");
      await transfer.getByText("4,950,001 – 5,000,000").waitFor();
      await transfer.getByLabel("Applications per batch").selectOption("25000");
      await transfer.getByText("Batch 1 of 76").waitFor();
      assert.equal(await slider.inputValue(), "1");
      await transfer.getByRole("button", { name: /Verify archive/ }).click();
    }
    const trial = p.getByRole("region", { name: "Recruiter query comparison" });
    await trial.getByLabel("Recruiter query percentile").selectOption("p50");
    await trial.getByText("Original query at p50").waitFor();
    if (process.env.TEST_PAIRED === "1") {
      assert.match(await trial.innerText(), /9 ms slower/);
      assert.match(
        await trial.innerText(),
        /81 assigned jobs and 904 applications/,
      );
      await trial.locator("summary").click();
      const writes = trial.getByRole("row").filter({ hasText: /temp writes/i });
      assert.deepEqual(await writes.locator("td").allTextContents(), [
        "2",
        "2",
      ]);
    } else {
      assert.match(await trial.innerText(), /Saved baseline only/);
      assert.equal(await trial.locator("table").count(), 0);
    }
    await trial.screenshot({
      path: require("node:path").join(
        require("node:os").tmpdir(),
        process.env.TEST_PAIRED === "1"
          ? "talentra-paired.png"
          : "talentra-q05.png",
      ),
    });
    const score = p.getByRole("region", { name: "Decision scorecard" });
    await score
      .getByRole("button", { name: /Applications with history/ })
      .click();
    assert.match(
      await score.locator("article").innerText(),
      /one history event/,
    );
    await score.getByText("Stakeholders", { exact: true }).click();
    const owner = score.getByLabel("Decision owner");
    assert.equal(await owner.locator("option").count(), 10);
    await owner.selectOption("Platform admin");
    await score.getByText(/Successful sessions alone/).waitFor();
    await score.getByText("KPI register", { exact: true }).click();
    await score.getByLabel("Impact group").selectOption("Operational");
    await score.getByLabel("Planning status").selectOption("Gap");
    await score.getByLabel("Find a metric").fill("failed login");
    await score.getByText("1 of 50 metrics").waitFor();
    await score.locator("summary").click();
    await score.getByText(/independent authentication attempts/).waitFor();
    await score.getByLabel("Find a metric").fill("zzzz");
    await score.getByText("0 of 50 metrics").waitFor();
    await score.getByText("Clear filters").click();
    await score.getByText("50 of 50 metrics").waitFor();
    await score.getByText("Access checks", { exact: true }).click();
    const detail = score.locator("article");
    assert.match(await detail.innerText(), /403.*404/);
    for (const [scenario, result] of [
      ["Wrong workspace", /expired credentials returned 401/],
      ["Hiring totals", /8 of 8 agreed/],
      ["Simultaneous requests", /7 of 7 waited/],
      ["Sign-in by role", /10 views opened/],
    ]) {
      await score.getByRole("button", { name: scenario }).click();
      assert.match(await detail.innerText(), result);
    }
    assert.equal(
      await detail.getByText("HTTP 200", { exact: true }).count(),
      10,
    );
    assert.equal(new URL(p.url()).hash, "#role-access");
    await p.reload({ waitUntil: "networkidle" });
    await detail.getByText("10 views opened").waitFor();
    await detail.getByRole("button", { name: /Denied/ }).click();
    assert.equal(
      await detail.getByText("HTTP 403", { exact: true }).count(),
      3,
    );
    assert.match(await detail.innerText(), /Recruiter opening billing/);
    await score
      .getByRole("button", { name: "Release review", exact: true })
      .click();
    assert.equal(new URL(p.url()).hash, "#release-review");
    await p.reload({ waitUntil: "networkidle" });
    const register = score.getByLabel("Review register");
    await register.waitFor();
    await score.getByRole("button", { name: /G8 · Release/ }).click();
    assert.match(await detail.innerText(), /restore a backup/);
    await register.selectOption("cases");
    await score.getByRole("button", { name: /AC-011/ }).click();
    assert.match(await detail.innerText(), /Retrying adds zero rows/);
    assert.match(await detail.innerText(), /No authorised external batch/);
    await register.selectOption("quality");
    await score.getByRole("button", { name: /NFR-002/ }).click();
    assert.match(await detail.innerText(), /Performance owner/);
    for (const [fragment, active] of [
      ["stakeholders", "Stakeholders"],
      ["kpi-register", "KPI register"],
      ["scorecard", "Measures"],
    ]) {
      await p.evaluate((part) => {
        location.hash = part;
      }, fragment);
      await score
        .getByRole("button", { name: active, exact: true, pressed: true })
        .waitFor();
    }
    for (const width of [360, 390, 768, 1101, 1280, 1440]) {
      await p.setViewportSize({ width, height: 900 });
      for (const view of [
        "Measures",
        "Stakeholders",
        "KPI register",
        "Access checks",
        "Release review",
      ]) {
        await score.getByText(view, { exact: true }).click();
        assert.equal(
          await p.evaluate(() => document.documentElement.scrollWidth),
          width,
        );
      }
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
