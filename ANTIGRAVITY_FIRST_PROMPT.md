You are the database implementation engineer for the Talentra hackathon project. Read the root `AGENTS.md`, `README.md`, `docs/architecture.md`, `docs/security_model.md`, `docs/decision_log.md`, and all migration filenames before acting.

The Neon CLI, Neon skills, and Neon MCP server are installed. The project is owned by a teammate who will invite me. Start with READ-ONLY Neon MCP inspection. List projects and shared projects visible to my account, identify the Talentra project only when unambiguous, describe its settings, list branches, and inspect the candidate development/integration branch. Do not create, update, delete, reset, restore, or migrate anything in this phase. Do not reveal or print any connection string, password, token, or API key.

Return a concise report with:
1. Exact project name and non-secret project ID.
2. Branch names and which one appears to be production vs integration/development (do not infer if ambiguous).
3. Database name(s), PostgreSQL version, region, compute state, and my effective access/permissions if exposed.
4. Whether a clean disposable development branch exists.
5. Any mismatch between the live database and the assumptions in this repo.
6. A safe recommended next action.

Important: Do not apply migrations or run write SQL. Stop after the inspection and ask me to confirm the exact development branch before any change.
