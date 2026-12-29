import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";

test("a deployment without laptop captures validates the committed release", (t) => {
  const root = mkdtempSync(join(tmpdir(), "talentra-release-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const site = join(root, "frontend");
  mkdirSync(join(site, "app", "benchmark"), { recursive: true });
  const script = join(site, "prepare-report.mjs");
  copyFileSync(new URL("./prepare-report.mjs", import.meta.url), script);
  const extracts = ["market", "industry-periods", "cities"];
  for (const name of extracts) {
    copyFileSync(new URL(`./app/${name}.json`, import.meta.url), join(site, "app", name + ".json"));
  }
  const original = readFileSync(new URL("./app/benchmark/results.json", import.meta.url), "utf8");
  function run(change) {
    const report = JSON.parse(original);
    change?.(report);
    writeFileSync(join(site, "app", "benchmark", "results.json"), JSON.stringify(report));
    return spawnSync(process.execPath, [script], { encoding: "utf8" });
  }
  const valid = run();
  assert.equal(valid.status, 0, valid.stderr);
  assert.match(valid.stdout, /Verified saved benchmark/);
  assert.equal(run((r) => r.total++).status, 1);
  assert.match(run((r) => r.audit.applicants = r.total + 1).stderr, /Invalid benchmark audit/);
  assert.match(run((r) => r.timings.queries[0].p99 = -1).stderr, /Invalid benchmark timing/);
  for (const name of extracts) {
    const path = join(site, "app", name + ".json");
    const saved = readFileSync(path, "utf8");
    const changed = saved.replace(/\b\d{3,}\b/, (points) => String(Number(points) + 1));
    assert.notEqual(saved, changed);
    writeFileSync(path, changed);
    const invalid = run();
    assert.equal(invalid.status, 1);
    assert.match(invalid.stderr, /Unverified market edition/);
    writeFileSync(path, saved);
  }
});
