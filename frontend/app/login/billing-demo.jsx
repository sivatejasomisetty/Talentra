"use client";
import { useState } from "react";
import { Finance, Seats } from "../operations";
import "../hiring.css";

const cutoff = "2027-01-15T08:00:00Z";
function plans(allocated) {
  return [
    {
      id: "team",
      plan_name: "Team plan",
      status: "active",
      occupied: 18 + allocated,
      maximum_users: 25,
      maximum_devices_per_user: 2,
      period_end: "2027-02-01T00:00:00Z",
    },
    {
      id: "sourcing",
      plan_name: "Sourcing plan",
      status: "active",
      occupied: 4,
      maximum_users: 5,
      maximum_devices_per_user: 1,
      period_end: null,
    },
  ];
}

export function WorkspaceDemo({ allocated, allocate, switchTo }) {
  return (
    <section
      className="workbench operations"
      aria-label="Sample workspace administration"
    >
      <h2>
        Plan the next <em>three seats.</em>
      </h2>
      <p>
        Three teammates are joining the Team plan. Simulate assigning their
        seats, then check which allocations need a subscription review. This
        sample sends no invitations.
      </p>
      <div className="tools">
        <button
          className="secondary"
          disabled={allocated === 3}
          onClick={() => allocate((n) => Math.min(n + 1, 3))}
        >
          Assign sample seat
        </button>
        <button
          className="secondary"
          disabled={!allocated}
          onClick={() => allocate(0)}
        >
          Reset seats
        </button>
        <button className="secondary" onClick={() => switchTo("billing_admin")}>
          Review as billing admin →
        </button>
      </div>
      <p role="status">
        {allocated} of 3 new teammates assigned · Sample snapshot 15 Jan 2027
      </p>
      <Seats licences={plans(allocated)} asOf={cutoff} />
    </section>
  );
}

export default function BillingDemo({ allocated }) {
  const [processed, setProcessed] = useState(false);
  const refunded = processed ? "750.00" : "250.00";
  const data = {
    as_of: cutoff,
    wallets: [],
    activity: [
      {
        currency_code: "INR",
        kind: "Invoices",
        status: "paid",
        records: 2,
        total: "12500.00",
      },
      {
        currency_code: "INR",
        kind: "Payment orders",
        status: "succeeded",
        records: 2,
        total: "12500.00",
      },
      {
        currency_code: "INR",
        kind: "Payment orders",
        status: "pending",
        records: 1,
        total: "900.00",
      },
      {
        currency_code: "INR",
        kind: "Refunds",
        status: "processed",
        records: processed ? 2 : 1,
        total: refunded,
      },
      ...(!processed
        ? [
            {
              currency_code: "INR",
              kind: "Refunds",
              status: "requested",
              records: 1,
              total: "500.00",
            },
          ]
        : []),
      {
        currency_code: "USD",
        kind: "Payment orders",
        status: "succeeded",
        records: 1,
        total: "140.00",
      },
    ],
    collections: [
      { currency_code: "INR", gross: "12500.00", refunded, conflicts: 0 },
      { currency_code: "USD", gross: "140.00", refunded: "0", conflicts: 0 },
    ],
    licences: plans(allocated),
  };
  return (
    <section className="workbench operations" aria-label="Sample billing">
      <h2>
        Follow a <em>refund.</em>
      </h2>
      <p>
        Two sample orders collected ₹8,000 and ₹4,500. The first already has a
        ₹250 refund. Simulate a second partial refund on that order, then
        compare INR and USD.
      </p>
      <button className="secondary" onClick={() => setProcessed(!processed)}>
        {processed ? "Reset sample refund" : "Simulate ₹500 refund"}
      </button>
      <p role="status">
        {processed
          ? "Sample refund processed. USD stays unchanged."
          : "The ₹500 request is pending. No money moves in this demo."}
      </p>
      <Finance data={data} />
    </section>
  );
}
