# Antigravity + Neon: Talentra next steps

## 1. Restart and verify the integration

The Neon CLI and user-level skills/MCP setup have been completed. Restart Antigravity so it reloads the MCP server and skills. In Antigravity, open the MCP/server panel and confirm the Neon server is connected. The installed server endpoint in this setup is `https://mcp.neon.tech/mcp`.

## 2. Wait for teammate invitation, then inspect read-only

After the teammate invites you, accept the invitation using the intended Neon account. Ask Antigravity to use Neon MCP to:

- list projects available to the signed-in account, including shared projects;
- identify the exact teammate-owned Talentra project;
- inspect project metadata and list branch names;
- identify the team's integration/development branch and current production branch;
- report which role/permissions are available to your account.

Do not create or alter anything during this inspection. Never ask the agent to print the privileged connection string.

## 3. Create or request a development branch

Ask the project owner to create a disposable branch such as `talentra-dev-<your-initials>` from the team's integration branch, or use Neon MCP to create it only after the project owner explicitly authorizes the write. Avoid `production` and `main` for experiments. Keep Git branches and Neon database branches conceptually separate.

## 4. Copy this repo into your Antigravity workspace

Extract the Talentra implementation package into the Git repository root. Keep `AGENTS.md` at the root. Commit the SQL migrations, tests, seed scripts, docs, and `.env.example`; never commit `.env`.

## 5. Use a read-only inspection prompt first

Paste the prompt in `ANTIGRAVITY_FIRST_PROMPT.md`. Do not request migration execution until the project/branch/database are positively identified and the human approves a write.

## 6. Run in small stages

1. Inspect branch and existing schema; save a baseline report.
2. Confirm this is a fresh disposable dev branch. If not fresh, stop and compare existing schema before proceeding.
3. Apply V001–V017 using the migration runner from a trusted local shell or the team's CI. Do not paste the shell script into Neon SQL Editor.
4. Run demo seed and functional smoke tests.
5. Run RLS and negative permission tests using the intended restricted application role, not a table owner/superuser.
6. Run gig overlap and wallet idempotency tests.
7. Capture row counts and benchmark query plans; only then consider larger seed sizes.

## 7. Important benchmark warning

The brief's laptop benchmark is 1,000,000 candidate profiles, 100,000 job requirements, and 5,000,000 applications. The default synthetic benchmark seed is smaller. Run the full data volume only on a suitable isolated local PostgreSQL/paid compute environment. Do not load it into a teammate's shared development branch or production.

## 8. Source of truth

Git is the source of truth for migrations. Neon branches are disposable database environments. One designated migration owner/CI job should apply migrations to the shared integration branch after review.
