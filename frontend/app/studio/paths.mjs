// Explore the graph in either direction. Keep each FK in its original
// child-to-parent order so a reverse traversal never swaps the key labels.
export function shortestPath(links, from, to) {
  if (from === to) return [];
  const queue = [[from, []]];
  const seen = new Set([from]);
  // Resolve equal-length paths in favour of domain records. Two records
  // can reference the same editor, tenant or lookup for unrelated reasons.
  const shared = ([, parent]) =>
    Number(
      parent.startsWith("master.") ||
        parent === "identity.user_account" ||
        parent === "tenant.tenant",
    );
  const ordered = [...links].sort((a, b) => shared(a) - shared(b));
  for (const [current, path] of queue) {
    for (const link of ordered) {
      const [a, b] = link;
      if (current !== a && current !== b) continue;
      const next = current === a ? b : a;
      if (seen.has(next)) continue;
      const steps = [...path, link];
      if (next === to) return steps;
      seen.add(next);
      queue.push([next, steps]);
    }
  }
  return null;
}
