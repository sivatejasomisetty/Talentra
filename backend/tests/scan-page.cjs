// Inject only into disposable pages that contain public or fixture data.
const axe = require("axe-core");
const tags = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"];

module.exports = async function scanner(page, failures) {
  // Install locally before navigation. No CDN or external audit service.
  await page.addInitScript({ content: axe.source });
  return async function inspect(name) {
    const { width } = page.viewportSize();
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
  };
};
