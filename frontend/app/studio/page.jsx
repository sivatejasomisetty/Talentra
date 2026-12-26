"use client";
import { useState, useEffect } from "react";
import ReportHeader from "../report-header";
import Categories from "./categories";
import Coverage from "./coverage";
import diagram from "./map.json";
import { scenario } from "../benchmark/scenario.mjs";
import { allocate } from "./model.mjs";
import snapshot from "../benchmark/results.json";

const rows = allocate(scenario(snapshot.at).cells);
const { tables, links } = diagram;
const ids = Object.keys(tables).sort((a, b) => (name(a) < name(b) ? -1 : 1));
function name(id) {
  return tables[id].slice(0, 2).join(".");
}
function TableName({ id }) {
  return name(id).split(/(?<=[._])/).map((part, index) => (
    <span key={index}>{part}<wbr /></span>
  ));
}
const modules = [...new Set(ids.map((id) => tables[id][0]))];
function Schema() {
  const [id, set] = useState(
    ids.find((k) => name(k) === "recruitment.application"),
  );
  const [query, search] = useState(""),
    [module, limit] = useState(""),
    [page, turn] = useState(0);
  const hits = ids.filter(
    (k) =>
      (!module || tables[k][0] === module) &&
      [name(k), ...tables[k][2].map((f) => f[0])].some((s) =>
        s.includes(query.trim().toLowerCase()),
      ),
  );
  const edges = links.filter(([a, b]) => a === id || b === id);
  const neighbors = [...new Set(edges.map(([a, b]) => (a === id ? b : a)))];
  const visible = neighbors.slice(page * 8, page * 8 + 8);
  function focus(k) {
    set(k);
    turn(0);
  }
  return (
    <section className="catalog">
      <div className="dataset">
        <span>
          {modules.length} modules · {ids.length} tables · {links.length}{" "}
          relationships
        </span>
        <a href="/benchmark">View database benchmark →</a>
      </div>
      <h1>
        Schema <em>explorer.</em>
      </h1>
      <Coverage inspect={table=>{
        const target=ids.find(k=>name(k)===table);
        if(!target)return;
        search("");limit("");focus(target);
        document.querySelector(".atlas").scrollIntoView({block:"start"});
      }}/>
      <div className="atlas">
        <aside>
          <div className="kicker">Table index</div>
          <input
            aria-label="Find a table or column"
            placeholder="Find table or column"
            value={query}
            onChange={(e) => search(e.target.value)}
          />
          <select
            aria-label="Module"
            value={module}
            onChange={(e) => limit(e.target.value)}
          >
            <option value="">All modules</option>
            {modules.map((s) => (
              <option key={s}>{s}</option>
            ))}
          </select>
          <small>
            {hits.length
              ? hits.length + " tables"
              : "No matches. Try another name or module."}
          </small>
          <div>
            {hits.map((k) => (
              <button key={k} aria-pressed={k === id} onClick={() => focus(k)}>
                <TableName id={k} />
              </button>
            ))}
          </div>
        </aside>
        <div>
          <div className="kicker">Selected table</div>
          <h3>{name(id)}</h3>
          <p>
            {edges.length} relationships · Choose a connected table to recenter
          </p>
          <div className="network">
            <svg
              viewBox="0 0 100 100"
              preserveAspectRatio="none"
              aria-hidden="true"
            >
              {visible.map((k, i) => (
                <path
                  key={k}
                  d={
                    "M50 50 L" +
                    (i % 2 ? 83 : 17) +
                    " " +
                    (12.5 + 25 * Math.floor(i / 2))
                  }
                  stroke="#8680c7"
                  strokeWidth=".35"
                />
              ))}
            </svg>
            <strong>{tables[id][1]}</strong>
            {visible.map((k, i) => (
              <button
                key={k}
                style={{
                  left: i % 2 ? "83%" : "17%",
                  top: 12.5 + 25 * Math.floor(i / 2) + "%",
                }}
                title={edges
                  .filter(([a, b]) => a === k || b === k)
                  .map((r) => r[2])
                  .join(", ")}
                onClick={() => focus(k)}
              >
                <TableName id={k} />
              </button>
            ))}
          </div>
          {neighbors.length > 8 && (
            <button
              onClick={() => turn((page + 1) % Math.ceil(neighbors.length / 8))}
            >
              Next connections · {page + 1}/{Math.ceil(neighbors.length / 8)}
            </button>
          )}
          <details>
            <summary>Foreign key constraints</summary>
            {edges.map(([a, b, f]) => (
              <p key={a + b + f}>
                {f} · {name(b)} → {name(a)}
              </p>
            ))}
          </details>
        </div>
        <section>
          <h3 className="kicker">Columns · {tables[id][2].length}</h3>
          {tables[id][2].map(([field, type, nullable, pk]) => (
            <div key={field}>
              {field}
              {pk && <b>PK</b>}
              <small>
                {type} · {nullable ? "nullable" : "required"}
              </small>
            </div>
          ))}
        </section>
      </div>
    </section>
  );
}
export default function Studio() {
  const [schema, show] = useState(false);
  useEffect(
    () => show(new URLSearchParams(location.search).get("view") === "schema"),
    [],
  );
  return (
    <main className="shell bench studio">
      <ReportHeader
        view={schema ? "Schema explorer" : "Job categories"}
        simulate={!schema}
        at={snapshot.at}
      />
      {schema ? (
        <Schema />
      ) : (
        <>
          <div className="dataset">
            <span>Illustrative hiring data · 12 months</span>
            <a href="/benchmark">View database benchmark →</a>
          </div>
          <Categories rows={rows} demo />
        </>
      )}
    </main>
  );
}
