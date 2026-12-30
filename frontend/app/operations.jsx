"use client";
import { useEffect, useState } from "react";
import "./operations.css";
import { reconcileCollections } from "./collections.mjs";

const when = (value) => new Date(value).toLocaleString();
const money = (code, value) =>
  code + " " + String(value).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
const segmentColors = ["#5146cf", "#ea672f", "#207a64", "#a8445a", "#907238"];

function Collections({ data, currency }) {
  const totals = reconcileCollections(
    currency,
    data.activity,
    data.collections,
  );
  if (!totals)
    return (
      <p className="attention" role="alert">
        Collections unavailable. Check payment amounts, currencies and linked
        refunds.
      </p>
    );
  if (totals.empty)
    return <p>No successful orders in {currency}. Refund rate unavailable.</p>;
  return (
    <section
      aria-label="Net collections"
      aria-live="polite"
      className="collections"
    >
      <div className="collectionFigures">
        <div>
          Net collections<h3>{money(currency, totals.net)}</h3>
        </div>
        <div>
          Refund rate by amount<h3>{totals.rate}</h3>
        </div>
      </div>
      <div className="billBar" aria-hidden="true">
        <span
          style={{
            width: 100 - totals.basisPoints / 100 + "%",
            background: segmentColors[0],
          }}
        />
        <span
          style={{
            width: totals.basisPoints / 100 + "%",
            background: segmentColors[1],
          }}
        />
      </div>
      <p>
        Successful orders {money(currency, totals.gross)} less processed refunds{" "}
        {money(currency, totals.refunded)}.
      </p>
      <details>
        <summary>How collections are calculated</summary>
        <p>
          Each successful order counts once. Partial refunds are added by order.
          The rate divides processed refund amounts by the original collections.
          Pending refunds, wallet balances and invoices do not enter the
          calculation. Collections alone cannot establish earned revenue.
        </p>
      </details>
    </section>
  );
}

export function Finance({ data }) {
  const [chosen, choose] = useState("");
  const currencies = [
    ...new Set(
      [...data.wallets, ...data.activity].map((item) => item.currency_code),
    ),
  ].sort();
  const currency = currencies.includes(chosen) ? chosen : currencies[0];
  const wallet = data.wallets.find((w) => w.currency_code === currency);
  const activity = data.activity.filter(
    (item) => item.currency_code === currency,
  );
  return (
    <>
      <div className="tools">
        {currencies.map((code) => (
          <button
            key={code}
            aria-pressed={currency === code}
            className="secondary"
            onClick={() => choose(code)}
          >
            {code}
          </button>
        ))}
      </div>
      {currency && <Collections data={data} currency={currency} />}
      {wallet ? (
        <article>
          <div>
            <span>Wallet balance · {wallet.status}</span>
            <h3>{money(currency, wallet.balance)}</h3>
          </div>
          <div>
            <b className={wallet.reconciled ? "" : "attention"}>
              {wallet.reconciled
                ? "Balance matches ledger"
                : "Review balance difference"}
            </b>
            <p>
              {wallet.entries} entries · {money(currency, wallet.ledger_total)}{" "}
              signed total
            </p>
          </div>
        </article>
      ) : (
        <p>No wallet recorded {currency && "for " + currency}.</p>
      )}
      <h3>Billing activity</h3>
      <p>
        All records in this workspace. Each bar shows the share of records by
        status. Invoices include tax. Orders and refunds follow separate
        lifecycles and can refer to the same purchase.
      </p>
      <div className="billingBreakdown">
        {["Invoices", "Payment orders", "Refunds"].map((kind) => {
          const entries = activity.filter((row) => row.kind === kind);
          const count = entries.reduce((sum, row) => sum + row.records, 0);
          return (
            <section key={kind}>
              <h4>{kind}</h4>
              {!entries.length ? (
                <p>No records</p>
              ) : (
                <>
                  <div className="billBar" aria-hidden="true">
                    {entries.map((r, i) => (
                      <span
                        key={r.status}
                        style={{
                          width: (100 * r.records) / count + "%",
                          background: segmentColors[i % segmentColors.length],
                        }}
                      />
                    ))}
                  </div>
                  {entries.map((r, i) => (
                    <div key={r.status} className="billLine">
                      <span>
                        <i
                          style={{
                            background: segmentColors[i % segmentColors.length],
                          }}
                        />
                        {r.status} · {r.records}
                      </span>
                      <strong>{money(currency, r.total)}</strong>
                    </div>
                  ))}
                </>
              )}
            </section>
          );
        })}
      </div>
      <h3>Seats &amp; licences</h3>
      <p>
        All plans, independent of the currency above. Access requires both an
        active licence and a current subscription period.
      </p>
      {!data.licences.length && <p>No licences recorded.</p>}
      {data.licences.map((l) => (
        <article key={l.id}>
          <div>
            <h3>{l.plan_name}</h3>
            <p>
              {l.status} ·{" "}
              {l.period_end
                ? "Period ends " + when(l.period_end)
                : "No current period"}
            </p>
          </div>
          <div>
            <b className={l.occupied > l.maximum_users ? "attention" : ""}>
              {l.occupied} / {l.maximum_users} seats
              {l.occupied > l.maximum_users
                ? " · Over capacity"
                : l.occupied === l.maximum_users
                  ? " · Full"
                  : ""}
            </b>
            <progress
              max={l.maximum_users}
              value={l.occupied}
              aria-label={l.plan_name + " occupied seats"}
            />
            <p>{l.maximum_devices_per_user} devices per user</p>
          </div>
        </article>
      ))}
    </>
  );
}

function Checks({ data }) {
  const controls = [
    ["Restricted database role", data.restricted],
    ["Read-only transaction", data.read_only],
    ["Repeatable read", data.consistent],
    ["No emergency access", data.ordinary_access],
  ];
  const problems = (table) =>
    !table.present
      ? ["Missing table"]
      : [
          !table.rls_active && "Row security inactive",
          !table.independent_owner && "Owner privileges",
          table.protected_history === false && "History can be changed",
        ].filter(Boolean);
  const count = data.tables.filter((table) => problems(table).length).length;
  return (
    <>
      <div className="billingBreakdown">
        {controls.map(([name, ok]) => (
          <section key={name}>
            <b className={ok ? "" : "attention"}>{ok ? "Pass" : "Review"}</b>
            <p>{name}</p>
          </section>
        ))}
      </div>
      <h3>
        {count} of {data.tables.length} tables need review
      </h3>
      <p>
        These checks inspect the API connection’s row security and ownership.
        For history tables they also check update, delete and truncate
        permissions. Policy correctness and recovery need separate tests.
      </p>
      {data.tables.map((table) => {
        const issues = problems(table);
        return (
          <article key={table.relation}>
            <code>{table.relation}</code>
            <b className={issues.length ? "attention" : ""}>
              {issues.length
                ? issues.join(" · ")
                : table.protected_history
                  ? "Pass · History protected"
                  : "Pass"}
            </b>
          </article>
        );
      })}
    </>
  );
}

export default function Operations({ user, tenant, platform = false }) {
  const [data, show] = useState(null);
  const [revision, refresh] = useState(0);
  const [error, say] = useState("");
  useEffect(() => {
    const control = new AbortController();
    show(null);
    say("");
    const headers = { Authorization: "Bearer " + user.access_token };
    if (!platform) headers["X-Tenant-Id"] = tenant;
    fetch(platform ? "/api/v1/platform/checks" : "/api/v1/billing", {
      headers,
      cache: "no-store",
      redirect: "error",
      signal: control.signal,
    })
      .then(async (r) => {
        if (!r.ok) throw Error();
        const result = await r.json();
        if (
          !result.as_of ||
          !(platform ? ["tables"] : ["activity", "wallets", "licences"]).every(
            (k) => Array.isArray(result[k]),
          )
        )
          throw Error();
        if (!control.signal.aborted) show(result);
      })
      .catch(() => {
        if (!control.signal.aborted)
          say("Report unavailable. Check your permissions and sign-in.");
      });
    return () => control.abort();
  }, [tenant, user, platform, revision]);
  return (
    <section className="workbench operations">
      <div className="tools">
        <button
          className="secondary"
          disabled={!data && !error}
          onClick={() => refresh((n) => n + 1)}
        >
          Refresh report
        </button>
        <p role="status">
          {error || (data ? "As of " + when(data.as_of) : "Loading report…")}
        </p>
      </div>
      {data && (platform ? <Checks data={data} /> : <Finance data={data} />)}
    </section>
  );
}
