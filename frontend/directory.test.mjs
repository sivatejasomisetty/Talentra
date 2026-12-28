import test from "node:test";
import assert from "node:assert/strict";
import { directoryChoices } from "./app/directory.mjs";
const row = {
  id: "00000000-0000-4000-8000-000000000102",
  tenant_name: "Nila Analytics",
};
test("TC-DIRECTORY separates a missing feature from zero active grants", () => {
  assert.equal(directoryChoices({ available: false, workspaces: [] }), null);
  assert.deepEqual(directoryChoices({ available: true, workspaces: [] }), []);
  assert.deepEqual(
    directoryChoices({
      available: true,
      workspaces: [{ ...row, phone: "omit" }],
    }),
    [row],
  );
});
test("TC-DIRECTORY refuses malformed or ambiguous options before opening anything", () => {
  for (const workspaces of [
    null,
    {},
    [row, row],
    [null],
    [{ ...row, id: "abc" }],
    [{ ...row, tenant_name: " " }],
    [{ ...row, tenant_name: "a".repeat(181) }],
  ]) {
    assert.throws(() => directoryChoices({ available: true, workspaces }));
  }
  assert.throws(() =>
    directoryChoices({ available: false, workspaces: [row] }),
  );
  assert.throws(() => directoryChoices({ available: "no", workspaces: [] }));
});
