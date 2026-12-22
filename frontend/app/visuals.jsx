"use client";
import { useState } from "react";

const palette = [
  "#5146cf",
  "#ed5929",
  "#18816f",
  "#d49819",
  "#a04e8b",
  "#417bae",
  "#766955",
  "#30374d",
];
const fmt = (n) => n.toLocaleString("en-US");
export function Mix({ rows, selected, onSelect, label }) {
  const [hover, inspect] = useState("");
  const sum = rows.reduce((t, [, n]) => t + n, 0);
  if (!sum) return <p>No applications in this selection.</p>;
  const keys = rows.map(([name]) => name).sort();
  const active = rows.find(([key]) => key === (hover || selected));
  const click = (key) => {
    inspect("");
    onSelect(key === selected ? "" : key);
  };
  const pct = (n) => ((100 * n) / sum).toFixed(1) + "%";
  let offset = 0;
  return (
    <div className="mix">
      <div className="ring">
        <svg
          viewBox="0 0 220 220"
          aria-label={label}
          role="img"
          onMouseLeave={() => inspect("")}
        >
          {rows.map(([key, n]) => {
            const start = offset;
            const length = (100 * n) / sum;
            offset += length;
            return (
              <circle
                key={key}
                cx="110"
                cy="110"
                r="85"
                pathLength="100"
                transform="rotate(-90 110 110)"
                stroke={palette[keys.indexOf(key) % palette.length]}
                strokeWidth={active?.[0] === key ? 36 : 29}
                fill="none"
                strokeDasharray={length + " " + (100 - length)}
                strokeDashoffset={-start}
                opacity={active && active[0] !== key ? 0.38 : 1}
                onMouseEnter={() => inspect(key)}
                onClick={() => click(key)}
              >
                <title>{[key, fmt(n), pct(n)].join(" · ")}</title>
              </circle>
            );
          })}
        </svg>
        <div className="ring-label">
          <strong>{active ? pct(active[1]) : fmt(sum)}</strong>
          <small>
            {active ? active[0].replaceAll("_", " ") : "Applications"}
          </small>
        </div>
      </div>
      <div>
        {rows.map(([key, n]) => (
          <button
            className="mix-item"
            key={key}
            aria-pressed={key === selected}
            onMouseEnter={() => inspect(key)}
            onMouseLeave={() => inspect("")}
            onClick={() => click(key)}
          >
            <i
              style={{
                background: palette[keys.indexOf(key) % palette.length],
              }}
            />
            <span>{key.replaceAll("_", " ")}</span>
            <b>{fmt(n)}</b>
            <small>{pct(n)}</small>
          </button>
        ))}
      </div>
    </div>
  );
}

export function Share({ path }) {
  const [copied, set] = useState("");
  const [fallback, manual] = useState("");
  async function copy() {
    const url = new URL(path, location.origin).href;
    try {
      await navigator.clipboard.writeText(url);
      set(path);
      manual("");
    } catch {
      manual(url);
    }
  }
  return (
    <div className="sharing">
      <button className="secondary" onClick={copy}>
        {copied === path ? "Link copied ✓" : "Copy view link ↗"}
      </button>
      {fallback && fallback.endsWith(path) && (
        <input
          aria-label="View link"
          readOnly
          value={fallback}
          onFocus={(e) => e.target.select()}
        />
      )}
    </div>
  );
}
