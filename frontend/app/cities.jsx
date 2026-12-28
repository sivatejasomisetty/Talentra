"use client";
import { useEffect, useState, useRef } from "react";
import { Share } from "./visuals";
import cities from "./cities.json";
import {
  change,
  growth,
  layout,
  readPair,
  replaceCity,
  initialCities,
} from "./cities.mjs";
import "./cities.css";

const names = Object.keys(cities);
const n = (value) => value.toLocaleString("en-US");
const positive = Object.values(cities).filter(
  (row) => row.current > row.prior,
).length;

function CityPlot({ pair, select }) {
  const box = useRef(null);
  const [width, resize] = useState(640);
  const [hover, inspect] = useState(null);
  useEffect(() => {
    const observer = new ResizeObserver(([entry]) => {
      if (entry.contentRect.width) resize(entry.contentRect.width);
    });
    observer.observe(box.current);
    return () => observer.disconnect();
  }, []);
  const { rows, height, limit } = layout(cities, width);
  const highlighted = hover || pair[1];
  function move(event, i) {
    const to = {
      ArrowLeft: i - 1,
      ArrowRight: i + 1,
      Home: 0,
      End: rows.length - 1,
    }[event.key];
    if (!Number.isInteger(to)) return;
    event.preventDefault();
    const buttons = box.current.querySelectorAll("button");
    buttons[Math.min(rows.length - 1, Math.max(0, to))].focus();
  }
  return (
    <div className="locationPlot">
      <div className="locationLegend">
        <span>{names.length - positive} declined</span>
        <span>{positive} rose</span>
      </div>
      <div className="locationReadout">
        <span>{highlighted}</span>
        <b>{change(growth(cities[highlighted]))}</b>
      </div>
      <div
        ref={box}
        className="locationDots"
        role="group"
        aria-label="Location changes from lowest to highest"
        style={{ height }}
        onMouseLeave={() => inspect(null)}
      >
        {rows.map(({ name, delta, x, y }, i) => (
          <button
            key={name}
            type="button"
            className={
              name === pair[0] ? "baseDot" : name === pair[1] ? "peerDot" : ""
            }
            style={{ left: (100 * x) / width + "%", bottom: y }}
            aria-label={name + ", " + change(delta)}
            title={name + " · " + change(delta)}
            aria-pressed={name === pair[1]}
            tabIndex={name === pair[1] ? 0 : -1}
            onKeyDown={(e) => move(e, i)}
            onFocus={() => inspect(name)}
            onBlur={() => inspect(null)}
            onMouseEnter={() => inspect(name)}
            onClick={() => select(1, name)}
          />
        ))}
      </div>
      <div className="locationTicks" aria-hidden="true">
        {[-limit, -limit / 2, 0, limit / 2, limit].map((tick) => (
          <span key={tick}>
            {tick > 0 ? "+" : ""}
            {tick}%
          </span>
        ))}
      </div>
      <p>
        Each dot is one location. Select a dot to change the comparison. Use the
        arrow keys to explore and Enter to select.
      </p>
    </div>
  );
}

export default function Cities({ source }) {
  const [pair, pick] = useState(initialCities);
  useEffect(
    () => pick(readPair(new URLSearchParams(location.search), cities)),
    [],
  );
  const select = (i, name) => pick((current) => replaceCity(current, i, name));
  const path =
    "/?" + new URLSearchParams({ base: pair[0], peer: pair[1] }) + "#cities";
  const gap = Math.abs(growth(cities[pair[0]]) - growth(cities[pair[1]]));
  return (
    <section id="cities" className="citySection" aria-label="City comparison">
      <div className="locationHeading">
        <div>
          <div className="kicker">India / Oct–Nov 2026 vs Oct–Nov 2025</div>
          <h2>
            Hiring by <em>location.</em>
          </h2>
        </div>
        <Share path={path} />
      </div>
      <div className="locationBody">
        <div className="locationChoices">
          <p>
            Compare how hiring activity changed across {names.length} locations
            over the same two months a year apart.
          </p>
          {pair.map((name, i) => {
            const row = cities[name];
            return (
              <div className="locationChoice" key={i}>
                <select
                  aria-label={i ? "Comparison location" : "Base location"}
                  value={name}
                  onChange={(event) => select(i, event.target.value)}
                >
                  {names.map((key) => (
                    <option key={key}>{key}</option>
                  ))}
                </select>
                <strong>{change(growth(row))}</strong>
                <span>
                  {row.region} · {n(row.prior)} → {n(row.current)} points
                </span>
              </div>
            );
          })}
          <p aria-live="polite" className="locationGap">
            Difference in growth rates{" "}
            <b>
              {gap > 0 && gap < 0.1 ? "<0.1" : gap.toFixed(1)} percentage points
            </b>
          </p>
        </div>
        <CityPlot pair={pair} select={select} />
      </div>
      <details>
        <summary>Source and calculation</summary>
        <p>
          For each location we divide the change in index points by its
          October–November 2025 level. The gap uses unrounded rates. Results can
          differ slightly from the publisher’s rounded percentages. The separate
          November column is excluded.
        </p>
        <p>
          JobSpeak measures listings and recruiter searches. Some locations
          cover multiple cities. The index excludes gigs, hyperlocal hiring and
          campus placements. It cannot predict a particular applicant’s chances.
        </p>
        <a href={source + "#page=10"} target="_blank" rel="noreferrer">
          City tables · pages 10–11 ↗
        </a>
      </details>
      <a
        className="locationSource"
        href={source + "#page=7"}
        target="_blank"
        rel="noreferrer"
      >
        Naukri JobSpeak · November 2026 ↗
      </a>
    </section>
  );
}
