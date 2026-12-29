"use client";
import { useState, useEffect } from "react";
import ReportHeader from "../report-header";
import Categories from "./categories";
import Archive from "./archive";
import Coverage from "./coverage";
import diagram from "./map.json";
import { shortestPath } from "./paths.mjs";
import { scenario } from "../benchmark/scenario.mjs";
import { allocate } from "./model.mjs";
import snapshot from "../benchmark/results.json";

const rows = allocate(scenario(snapshot.at).cells);
const { tables, links, views, rls, introduced, version } = diagram;
const ids = Object.keys(tables).sort();
function TableName({ id }) {
  return id.split(/(?<=[._])/).map((part, index) => (
    <span key={index}>
      {part}
      <wbr />
    </span>
  ));
}
const modules = [...new Set(ids.map((id) => id.split(".")[0]))];
const examples = [
  ["Job ownership", "recruitment.application", "recruitment.job_requirement"],
  [
    "Campus access",
    "recruitment.application_visibility_grant",
    "profile.candidate_profile",
  ],
  ["Gig fulfilment", "gig.external_fulfilment_reference", "gig.gig_request"],
  ["Reporting", "analytics.fact_application", "analytics.dim_job_version"],
];
function Constraint({ link: [child, parent, label, local, remote] }) {
  return (
    <li>
      <strong>{child}</strong> ({local.join(", ")})<span> → </span>
      <strong>{parent}</strong> ({remote.join(", ")})<small>{label}</small>
    </li>
  );
}
function Trace({ id, target, select }) {
  const path = target && shortestPath(links, id, target);
  return (
    <div className="keyTrace">
      <label>
        Trace a relationship
        <select value={target} onChange={(e) => select(e.target.value)}>
          <option value="">Choose a destination</option>
          {ids
            .filter((k) => !views.includes(k))
            .map((k) => (
              <option key={k}>{k}</option>
            ))}
        </select>
      </label>
      <div aria-live="polite">
        {target &&
          (path === null ? (
            <p>No foreign key path connects these tables.</p>
          ) : !path.length ? (
            <p>You’re already viewing this table.</p>
          ) : (
            <>
              <p>
                Shortest path · {path.length}{" "}
                {path.length === 1 ? "key" : "keys"}
              </p>
              <ol className="keyList">
                {path.map((link) => (
                  <Constraint key={link[0] + link[2]} link={link} />
                ))}
              </ol>
              <small>
                Arrows point to referenced keys. A link alone grants no access.
              </small>
            </>
          ))}
      </div>
    </div>
  );
}
function Schema() {
  const [id, set] = useState(examples[0][1]);
  const [target, select] = useState("");
  const view = views.includes(id);
  const [query, search] = useState(""),
    [module, limit] = useState(""),
    [page, turn] = useState(0);
  const hits = ids.filter(
    (k) =>
      (!module || k.startsWith(module + ".")) &&
      [k, ...tables[k].map((f) => f[0])].some((s) =>
        s.includes(query.trim().toLowerCase()),
      ),
  );
  const edges = links.filter(([a, b]) => a === id || b === id);
  const neighbors = [
    ...new Set(edges.map(([a, b]) => (a === id ? b : a))),
  ].filter((k) => k !== id);
  const visible = neighbors.slice(page * 8, page * 8 + 8);
  function focus(k) {
    set(k);
    select("");
    turn(0);
  }
  return (
    <section className="catalog">
      <div className="dataset">
        <span>
          {modules.length} schemas · {ids.length - views.length} tables ·{" "}
          {views.length} views · {links.length} foreign keys
        </span>
        <a href="/benchmark">View database benchmark →</a>
      </div>
      <h1>
        Schema <em>explorer.</em>
      </h1>
      <Coverage
        inspect={(table) => {
          if (!ids.includes(table)) return;
          search("");
          limit("");
          focus(table);
          document.querySelector(".atlas").scrollIntoView({ block: "start" });
        }}
      />
      <div className="traceExamples">
        <span className="kicker">Explore a workflow</span>
        {examples.map(([title, start, end]) => (
          <button
            className="secondary"
            key={title}
            aria-pressed={start === id && end === target}
            onClick={() => {
              search("");
              limit("");
              focus(start);
              select(end);
            }}
          >
            {title}
          </button>
        ))}
      </div>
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
              ? hits.length + (hits.length === 1 ? " match" : " matches")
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
          <div className="kicker">
            {view ? "View" : "Table"} · {introduced[id]}
          </div>
          <h3>{id}</h3>
          {view ? (
            <p>
              View output columns are listed separately. Views have no declared
              foreign keys.
            </p>
          ) : (
            <>
              <p className="securityState">
                Row security · {rls[id] || "not enabled"} · {edges.length}{" "}
                foreign {edges.length === 1 ? "key" : "keys"}
              </p>
              <Trace id={id} target={target} select={select} />
              {neighbors.length > 0 && (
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
                  <strong>{id.split(".")[1]}</strong>
                  {visible.map((k, i) => (
                    <button
                      key={k}
                      style={{
                        left: i % 2 ? "83%" : "17%",
                        top: 12.5 + 25 * Math.floor(i / 2) + "%",
                      }}
                      title={edges
                        .filter(
                          ([a, b]) =>
                            (a === k && b === id) || (b === k && a === id),
                        )
                        .map((r) => r[2])
                        .join(", ")}
                      onClick={() => focus(k)}
                    >
                      <TableName id={k} />
                    </button>
                  ))}
                </div>
              )}
              {neighbors.length > 8 && (
                <button
                  onClick={() =>
                    turn((page + 1) % Math.ceil(neighbors.length / 8))
                  }
                >
                  Next connections · {page + 1}/
                  {Math.ceil(neighbors.length / 8)}
                </button>
              )}
              {edges.length > 0 && (
                <details key={id}>
                  <summary>Foreign key constraints</summary>
                  <ul className="keyList">
                    {edges.map((link) => (
                      <Constraint key={link[0] + link[2]} link={link} />
                    ))}
                  </ul>
                </details>
              )}
            </>
          )}
        </div>
        <section>
          <h3 className="kicker">Columns · {tables[id].length}</h3>
          {tables[id].map(([field, type, nullable, pk]) => (
            <div key={field}>
              {field}
              {pk && <b>PK</b>}
              {edges.some(
                ([child, , , local]) => child === id && local.includes(field),
              ) && <b>FK</b>}
              {!view && (
                <small>
                  {type} · {nullable ? "nullable" : "required"}
                </small>
              )}
            </div>
          ))}
        </section>
      </div>
    </section>
  );
}
export default function Studio() {
  const [view, show] = useState("");
  useEffect(() => {
    show(new URLSearchParams(location.search).get("view"));
  }, []);
  const schema = view === "schema";
  const simulated = view === "simulation";
  return (
    <main className="shell bench studio">
      <ReportHeader
        view={schema ? "Schema explorer" : "Job categories"}
        simulate={simulated}
        at={snapshot.at}
        schemaVersion={version}
      />
      {schema ? (
        <Schema />
      ) : simulated ? (
        <>
          <div className="dataset">
            <span>Illustrative hiring data · 365 days</span>
            <a href="/studio">Compare benchmark categories →</a>
          </div>
          <Categories rows={rows} demo sampleEnd={snapshot.at} />
        </>
      ) : (
        <Archive />
      )}
    </main>
  );
}
