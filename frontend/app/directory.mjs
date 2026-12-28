const identifier = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/;

export function directoryChoices(reply) {
  const invalid = () => {
    throw Error("Invalid workspace list");
  };
  if (typeof reply?.available !== "boolean" || !Array.isArray(reply.workspaces))
    invalid();
  if (!reply.available) {
    if (reply.workspaces.length) invalid();
    return null;
  }
  const seen = new Set();
  return reply.workspaces.map(({ id, tenant_name }) => {
    if (
      typeof id !== "string" ||
      !identifier.test(id) ||
      seen.has(id) ||
      typeof tenant_name !== "string" ||
      !tenant_name.trim() ||
      Array.from(tenant_name).length > 180
    )
      invalid();
    seen.add(id);
    return { id, tenant_name: tenant_name.trim() };
  });
}
