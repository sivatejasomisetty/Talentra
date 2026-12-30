import test from "node:test";
import assert from "node:assert/strict";
import { reconcileCollections } from "./app/collections.mjs";

function report(gross, refunded, override = {}) {
  return reconcileCollections(
    "INR",
    [
      {
        kind: "Payment orders",
        status: "succeeded",
        currency_code: "INR",
        total: gross,
      },
      {
        kind: "Refunds",
        status: "processed",
        currency_code: "INR",
        total: refunded,
      },
      {
        kind: "Refunds",
        status: "requested",
        currency_code: "INR",
        total: "78.00",
      },
      {
        kind: "Refunds",
        status: "processed",
        currency_code: "USD",
        total: "920.00",
      },
    ],
    [{ currency_code: "INR", gross, refunded, conflicts: 0, ...override }],
  );
}
test("collections retain minor units and do not round a partial refund to zero or full", () => {
  assert.equal(
    report("9876543210987654.03", "0.01").net,
    "9876543210987654.02",
  );
  assert.equal(report("9876543210987654.03", "0.01").rate, "<0.01%");
  assert.equal(report("10000.00", "9999.99").rate, ">99.99%");
  assert.equal(report("30.00", "30.00").rate, "100.00%");
  assert.equal(report("30.00", "30.00").net, "0.00");
  assert.equal(report("30.00", "10.00").rate, "33.33%");
});
test("missing, excess, invalid or disputed totals cannot produce a net amount", () => {
  assert.deepEqual(reconcileCollections("INR", [], []), { empty: true });
  assert.equal(report("12.50", "12.51"), null);
  assert.equal(report("12.50", "12.501"), null);
  assert.equal(report("12.50", "1.50", { conflicts: 1 }), null);
  assert.equal(report("12.50", "1.50", { refunded: "1.49" }), null);
  assert.equal(report("12.50", "1.50", { currency_code: "USD" }), null);
});
