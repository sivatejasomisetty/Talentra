import test from "node:test";
import assert from "node:assert/strict";
import { selectInsightsMode } from "./app/insights/mode.mjs";

test("connected analytics routes select the authenticated live workspace", () => {
  assert.equal(selectInsightsMode("https://api.example.test"), "live");
});

test("unconnected public builds keep the clearly synthetic explorer", () => {
  assert.equal(selectInsightsMode(undefined), "simulation");
  assert.equal(selectInsightsMode(""), "simulation");
});
