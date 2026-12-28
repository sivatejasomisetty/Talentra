const { chromium } = require("playwright");
const { pathToFileURL } = require("node:url");
const { resolve } = require("node:path");
const { readFile } = require("node:fs/promises");
const assert = require("node:assert/strict");

(async () => {
  const browser = await chromium.launch({ channel: "chrome" });
  try {
    const page = await browser.newPage();
    const errors = [];
    page.on("pageerror", (err) => errors.push(err.message));
    page.setDefaultTimeout(12000);
    await page.goto(
      pathToFileURL(resolve(__dirname, "../../docs/data_dictionary.html")).href,
    );
    const search = page.locator("#search");
    await search.fill("recruitment.application");
    await page
      .locator('[data-inspect-table="recruitment.application"]')
      .first()
      .click();
    assert.match(
      await page.locator("#detail-foreign").innerText(),
      /job_requirement_id, tenant_id.*job_requirement.*id, tenant_id/,
    );
    await page.locator("#close-table-detail").click();
    await search.fill("profile.candidate_contact");
    await page
      .locator('[data-inspect-table="profile.candidate_contact"]')
      .first()
      .click();
    assert.match(
      await page.locator("#detail-indexes").innerText(),
      /WHERE .*is_primary/,
    );
    await page.locator("#close-table-detail").click();
    const download = page.waitForEvent("download");
    await page.locator("#export-csv").click();
    const csv = await readFile(await (await download).path(), "utf8");
    assert.match(csv, /phone_country_code/);
    assert.match(csv, /row_version/);
    assert.match(csv, /WHERE .*is_primary/);
    assert.deepEqual(errors, []);
    console.log(
      "Dictionary search, composite reference, partial uniqueness and CSV passed",
    );
  } finally {
    await browser.close();
  }
})().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
