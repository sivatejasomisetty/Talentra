import "./workspace-picker.css";

export default function WorkspacePicker({
  directory,
  selected,
  onSelect,
  retry,
  busy,
  refresh,
}) {
  if (!directory) return null;
  if (directory.status === "pending")
    return <p role="status">Finding your workspaces…</p>;
  const options = directory.items;
  return (
    <section className="workspacePicker" aria-label="Workspace selection">
      {options.length > 0 ? (
        <>
          <div>
            <div className="kicker">Workspace</div>
            {options.length === 1 ? (
              <strong>{options[0].tenant_name}</strong>
            ) : (
              <select
                aria-label="Your workspaces"
                disabled={busy}
                value={selected}
                onChange={(e) => onSelect(e.target.value)}
              >
                <option value="" disabled>
                  Choose a workspace
                </option>
                {options.map(({ id, tenant_name }) => (
                  <option key={id} value={id}>
                    {tenant_name} · {id.slice(-8)}
                  </option>
                ))}
              </select>
            )}
          </div>
          {selected && refresh && (
            <button className="secondary" disabled={busy} onClick={refresh}>
              {busy ? "Loading…" : "Refresh data"}
            </button>
          )}
        </>
      ) : (
        <p role="status">
          {directory.status === "failed"
            ? "Could not load your workspace list. Retry or use your invitation."
            : directory.status === "denied"
              ? "Refresh your workspace list to check access."
              : "No active workspace for this role. Ask your administrator to check your membership."}
        </p>
      )}
      <button disabled={busy} className="secondary" onClick={retry}>
        {directory.status === "failed" ? "Retry lookup" : "Check access again"}
      </button>
    </section>
  );
}
