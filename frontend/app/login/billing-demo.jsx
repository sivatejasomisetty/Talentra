"use client";
import { useState } from "react";
import { Finance } from "../operations";
import "../hiring.css";

export default function BillingDemo() {
  const [processed, setProcessed] = useState(false);
  const refunded = processed ? "750.00" : "250.00";
  const data = {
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
    licences: [
      {
        id: "team",
        plan_name: "Team plan",
        status: "active",
        occupied: 18,
        maximum_users: 25,
        maximum_devices_per_user: 2,
        period_end: "2027-02-01T00:00:00Z",
      },
    ],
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
