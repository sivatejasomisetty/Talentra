// PostgreSQL numeric(14,2) values can exceed safe integer precision in aggregate.
function minor(value) {
  if (typeof value !== "string" || !/^\d+(?:\.\d{1,2})?$/.test(value))
    return null;
  const [whole, fraction = ""] = value.split(".");
  return BigInt(whole + fraction.padEnd(2, "0"));
}

export function reconcileCollections(currency, activity, totals) {
  if (!Array.isArray(totals)) return null;
  const matches = totals.filter((r) => r?.currency_code === currency);
  const orders = activity.filter(
    (r) => r.currency_code === currency && r.kind === "Payment orders",
  );
  const refunds = activity.filter(
    (r) =>
      r.currency_code === currency &&
      r.kind === "Refunds" &&
      r.status === "processed",
  );
  const succeeded = orders.filter((r) => r.status === "succeeded");
  if (!orders.length && !refunds.length && !matches.length)
    return { empty: true };
  if (
    matches.length !== 1 ||
    matches[0].conflicts !== 0 ||
    !orders.length ||
    succeeded.length > 1 ||
    refunds.length > 1
  )
    return null;
  const gross = minor(matches[0].gross);
  const refunded = minor(matches[0].refunded);
  if (
    gross === null ||
    refunded === null ||
    refunded > gross ||
    gross !== (succeeded.length ? minor(succeeded[0].total) : 0n) ||
    refunded !== (refunds.length ? minor(refunds[0].total) : 0n) ||
    gross > 0n !== Boolean(succeeded.length) ||
    refunded > 0n !== Boolean(refunds.length)
  )
    return null;
  if (!gross) return { empty: true };
  const net = gross - refunded;
  const bp = (refunded * 10000n + gross / 2n) / gross;
  return {
    net: String(net / 100n) + "." + String(net % 100n).padStart(2, "0"),
    rate:
      refunded && !bp
        ? "<0.01%"
        : net && bp === 10000n
          ? ">99.99%"
          : (Number(bp) / 100).toFixed(2) + "%",
    basisPoints: Number(bp),
    gross: matches[0].gross,
    refunded: matches[0].refunded,
  };
}
