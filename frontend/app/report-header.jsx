const sections = [
  ["Overview", "/simulation"],
  ["Analytics", "/insights"],
  ["Job categories", "/studio"],
  ["Schema explorer", "/studio?view=schema"],
  ["PostgreSQL", "/evidence"],
  ["Workspaces", "/login"],
];

export default function ReportHeader({ view, select, simulate, at, schemaVersion }) {
  const schema = view === "Schema explorer";
  return (
    <>
      <header className="topbar">
        <Wordmark />
        <nav id="tabs" aria-label="Talentra reports">
          {sections.map(([name, href]) =>
            select && name === "Overview" ? (
              <button
                key={name}
                aria-pressed={view === name}
                onClick={() => select(name)}
              >
                {name}
              </button>
            ) : (
              <a
                key={name}
                href={href}
                aria-current={view === name ? "page" : undefined}
              >
                {name}
              </a>
            ),
          )}
        </nav>
        <span className="report-badge demo">
          {schema
            ? "Schema snapshot"
            : simulate
              ? "Hiring simulation"
              : "Synthetic benchmark"}
        </span>
      </header>
      {schema ? (
        <div className="stamp">
          PostgreSQL design · Migration runner and V001–{schemaVersion} · Offline
        </div>
      ) : (
        <div className="stamp">
          {simulate
            ? "Simulated applications through"
            : "PostgreSQL snapshot ·"}{" "}
          {new Date(at).toLocaleString("en-GB", {
            timeZone: "Asia/Kolkata",
            day: "numeric",
            month: "short",
            year: "numeric",
            hour: "2-digit",
            minute: "2-digit",
          })}{" "}
          IST
        </div>
      )}
    </>
  );
}

export function Wordmark() {
  return (
    <a className="wordmark" href="/">
      <svg width="32" height="32" viewBox="0 0 32 32" aria-hidden="true">
        <path fill="#fa5426" d="M1 3h30v8H20v18h-8V11H1z" />
        <path
          d="M1 13h9v9a9 9 0 0 1-9-9m30 0h-9v9a9 9 0 0 0 9-9"
          fill="currentColor"
        />
      </svg>
      talentra
    </a>
  );
}
