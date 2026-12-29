import { test } from "node:test";
import assert from "node:assert/strict";
import {
  calendar,
  categoryCsv,
  comparison,
  sameCategories,
} from "./app/studio/category-series.mjs";
import { previewData, validateOverview } from "./app/data.js";

const rows = [
  { month: "2026-02", label: "Hardware", value: 7, joined: 1 },
  { month: "2025-12", label: "Software", value: 8, joined: 2 },
];

test("fill internal and trailing UTC months without creating any new submissions", () => {
  const { months, cells } = calendar(rows, "2026-03");
  assert.deepEqual(months, ["2025-12", "2026-01", "2026-02", "2026-03"]);
  assert.equal(cells.length, 8);
  assert.deepEqual(
    cells.filter((r) => r.value),
    rows.toReversed(),
  );
  assert.ok(cells.filter((r) => !r.value).every((r) => r.joined === 0));
  assert.equal(calendar([], "2026-03").months.length, 0);
});

test("only compare complete months with a nonzero denominator for the selected measure", () => {
  const previous = { month: "2025-12", value: 8, joined: 0 };
  const next = { month: "2026-01", value: 6, joined: 1 };
  assert.match(
    comparison(next, previous, "value", "2026-02"),
    /-2 vs 2025-12 · -25%/,
  );
  assert.match(
    comparison(next, previous, "joined", "2026-02"),
    /no prior volume/,
  );
  assert.match(comparison(next, previous, "value", "2026-01"), /in progress/);
  assert.match(
    comparison(previous, null, "value", "2026-02"),
    /First observed/,
  );
});

test("a family or joined-count transfer matters even at an unchanged grand total", () => {
  assert.ok(sameCategories(rows, rows.toReversed()));
  assert.ok(
    !sameCategories(
      rows,
      rows.map((r, i) => ({ ...r, joined: rows[1 - i].joined })),
    ),
  );
  assert.ok(
    !sameCategories(
      rows,
      rows.map((r, i) => ({ ...r, label: rows[1 - i].label })),
    ),
  );
});

test("workspace CSV retains cutoff precision and suppresses identifiers and formula labels", () => {
  const report = {
    ...previewData,
    report_role: "recruiter",
    snapshot_at: "2026-03-01T04:30:00.123456+05:30",
  };
  const csv = categoryCsv([{ ...rows[0], label: '=1+"2"' }], report);
  assert.ok(csv.includes('"\'=1+""2"""'));
  assert.ok(csv.endsWith(",7,1,recruiter,2026-02-28T23:00:00.123456Z"));
  assert.ok(!csv.includes(report.tenant_id));
  assert.ok(!categoryCsv(rows).includes("Report role"));
});

test("a future category month is invalid even when every count stays the same", () => {
  const data = structuredClone(previewData);
  data.category_months.push({
    month: "2027-01",
    value: 0,
    joined: 0,
    label: "Hardware",
  });
  assert.throws(() => validateOverview(data), /Category/);
});
