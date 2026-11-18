# Switchboard - guide

## Purpose

Switchboard is a set-up pattern for safe AI coding agents on Databricks.
It uses Databricks features together:
- Unity AI Gateway routes all model calls of Claude Code and Codex.
- MCP services give the agents governed access to SQL, GitHub and the
  workspace.
- Unity Catalog skills give the agents the team's coding standards.

This repository holds the configs, the scripts and one MCP server that set
up the pattern on a workspace.

## Who uses it

- Data engineers who use Claude Code or Codex on Databricks work.
- Platform teams who must control and record the AI use of engineers.
- Solution architects who show the pattern to a customer.

## How it works

1. The engineer signs in to the Databricks CLI with the profile `DEFAULT`.
2. Claude Code or Codex starts with the Switchboard config. The config sets
   the Unity AI Gateway URL of the workspace as the model endpoint.
3. For each model call, the agent gets a short-lived token from the
   Databricks CLI. No token is stored in a file (route A).
4. Unity AI Gateway sends the call to the model service or the model
   provider service, and records it in `system.ai_gateway.usage`.
5. The agent starts its MCP servers with `ug mcp-proxy`. The proxy
   connects to the managed MCP services (`system.ai.dbsql`,
   `system.ai.github`) and to the databricks-ops App.
6. The databricks-ops App answers with the identity of the engineer. It
   can read the workspace, jobs and compute. It cannot change them.
7. In `skills-registry/`, Claude Code loads the 4 team skills. The agent
   applies the naming and coding standards when it writes code.

## What it creates

| Item | Where | Content |
|---|---|---|
| Claude Code settings (route A) | `gateway-config/.claude/settings.json` (from the example file) | Gateway URL, model service, `apiKeyHelper` |
| Codex provider and profile | `~/.codex/config.toml`, `~/.codex/databricks.config.toml` | Gateway URL, provider service header, auth command |
| Claude Code settings (route B) | `ug-gateway/.claude/settings.json` (from the example file) | Gateway URL, model, provider service and gateway token headers |
| MCP client config | `gateway-config/.mcp.json` | 3 MCP servers through `ug mcp-proxy` |
| Databricks App `databricks-ops` | Workspace | Read-only MCP server with 12 tools |
| App source folder | `/Workspace/Users/<user>/apps/databricks-ops` | The App files |
| Team skills | `skills-registry/.claude/skills/` | 4 `SKILL.md` files |
| Check output | `gateway-config/scripts/check-output.txt` | Output of the check script |

## Databricks features it uses

- Unity AI Gateway: model services, model provider services, the
  Anthropic and Codex (OpenAI Responses) endpoints.
- Unity AI Gateway MCP services: `system.ai.dbsql`, `system.ai.github`
  (the check script also lists `system.ai.genie_one_mcp`).
- Databricks Apps with user authorization (user API scopes `sql` and
  `workspace.workspace:read`).
- Unity Catalog skills (schema `skills.team_standards`).
- System table `system.ai_gateway.usage`.
- Databricks CLI OAuth tokens (`databricks auth token`).
- Databricks SDK for Python.

## Security

- Route A stores no token. The agents run `databricks auth token` and get
  a new token every 15 minutes.
- Route B uses a gateway token. Keep it only in
  `ug-gateway/.claude/settings.json`. Git ignores this file. Never commit
  or share it.
- Git ignores `gateway-config/.claude/` and `ug-gateway/.claude/`. Use the
  example files to make new settings.
- The check script never prints a token. It shows only the comment and the
  expiry of personal access tokens.
- The databricks-ops App uses the token of the caller for each request. It
  has no service principal fallback. No tool changes a Databricks object.
- All model calls go through the gateway, so the platform team sees them
  in `system.ai_gateway.usage`.

## Limits

- The configs are for one workspace. The workspace host, the org ID and
  the `ug` path are in the files. Change them for your workspace (see
  `docs/setup.md`).
- Route B depends on a subscription provider service and a gateway token.
  This repository does not create them.
- The repository does not create the model services, the model provider
  services or the skills schema. They must exist in Unity AI Gateway and
  Unity Catalog.
- `download_notebook` and `download_folder` save files on the App server,
  not on the computer of the engineer.
- `list_jobs`, `list_clusters` and `list_warehouses` return what the
  caller can see.
- Genie Code does not connect through Unity AI Gateway. The check script
  only lists its skills folders.
- `skills-registry/.mcp.json` uses the command `ucode`. The other MCP
  config uses `ug`. Use the CLI name that your installation has.

See `spec/switchboard-v1.md` for the full design.
