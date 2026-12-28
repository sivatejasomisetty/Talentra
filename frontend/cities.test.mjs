import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import {
  growth,
  change,
  layout,
  initialCities,
  replaceCity,
  readPair,
} from "./app/cities.mjs";

const cities = JSON.parse(
  readFileSync(new URL("./app/cities.json", import.meta.url), "utf8"),
);

test("The combined October–November comparison uses displayed points and an unrounded gap", () => {
  const all = Object.values(cities).map(growth);
  assert.equal(all.filter((x) => x > 0).length, 31);
  assert.equal(all.filter((x) => x < 0).length, 32);
  const [a, b] = initialCities.map((name) => growth(cities[name]));
  assert.deepEqual(
    [change(a), change(b), (b - a).toFixed(1)],
    ["+2.5%", "+5.5%", "3.1"],
  );
  assert.equal(change(growth(cities.Mysuru)), "+0.2%");
  assert.equal(change(growth(cities.Bhopal)), "-4.5%");
});

test("City comparisons survive sharing and reject invalid or repeated selections", () => {
  const pair = ["Hubli", "Hyderabad / Secunderabad"];
  assert.deepEqual(
    readPair(new URLSearchParams({ base: pair[0], peer: pair[1] }), cities),
    pair,
  );
  for (const query of [
    "",
    "base=Hubli",
    "base=Hubli&peer=Hubli",
    "base=constructor&peer=Hubli",
    "base=Unknown&peer=Nellore",
  ])
    assert.deepEqual(
      readPair(new URLSearchParams(query), cities),
      initialCities,
    );
  assert.deepEqual(replaceCity(pair, 0, pair[1]), [pair[1], pair[0]]);
  assert.deepEqual(replaceCity(pair, 1, "Nellore"), ["Hubli", "Nellore"]);
});

test("All location buttons remain inside the plot and separately selectable", () => {
  for (const width of [235, 316, 560, 1000]) {
    const { rows, height } = layout(cities, width);
    assert.equal(rows.length, 63);
    assert.equal(rows[0].name, "Hubli");
    assert.equal(rows.at(-1).name, "Nellore");
    for (const [i, a] of rows.entries()) {
      assert.ok(
        a.x >= 12 && a.x <= width - 12 && a.y >= 12 && a.y <= height - 12,
      );
      for (const b of rows.slice(i + 1)) {
        assert.ok(b.x >= a.x);
        assert.ok(b.x - a.x >= 24 || Math.abs(b.y - a.y) >= 24);
      }
    }
  }
});
