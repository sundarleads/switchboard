# Switchboard

Safe AI coding agents for engineers, through Unity AI Gateway, MCP servers and team skills on Databricks.

Engineers want to use Claude Code and Codex on Databricks work. The
platform team must control which models they use, what the agents can
reach, and which standards they follow. Switchboard is a set-up pattern
that puts all model calls through Unity AI Gateway, connects the agents to
governed MCP servers, and gives them the team's coding standards as skills.
This repository holds the configs, the scripts and one read-only MCP server
for the pattern.

## What it does

| Part | Folder | What it gives |
|---|---|---|
| Route A | `gateway-config/` | Claude Code and Codex through Unity AI Gateway (API-key provider), with no stored token |
| Route B | `ug-gateway/` | Claude Code through a subscription provider service |
| MCP servers | `gateway-config/.mcp.json` | SQL, GitHub and workspace access through `ug mcp-proxy` |
| databricks-ops | `mcp-server/` | A read-only Databricks App with 12 tools for workspace, jobs and compute |
| Team skills | `skills-registry/` | 4 coding standards: Unity Catalog naming, SQL style, PySpark style, workflow asset naming |
| Check | `gateway-config/scripts/check-switchboard.sh` | A read-only check of the routes, MCP servers, skills and usage table |

## What you need

- A Databricks workspace with Unity AI Gateway, and the right to create a
  Databricks App.
- The model services, model provider services and MCP services in
  [docs/setup.md](docs/setup.md). This repository does not create them.
- The Databricks CLI (profile `DEFAULT`), `jq` and the Unity AI Gateway CLI
  (`ug`).
- Claude Code, and Codex 0.134 or later for the Codex route.

## Quick start

1. Run `databricks auth login --profile DEFAULT`.
2. Copy `gateway-config/claude-settings.example.json` to `gateway-config/.claude/settings.json`.
3. Replace `<workspace-host>` in that file with your workspace host.
4. Run `bash mcp-server/deploy-app.sh` to deploy the databricks-ops App.
5. Run `bash gateway-config/scripts/check-switchboard.sh`.
6. Start Claude Code in `gateway-config/`.

The full steps, with Codex, route B and the placeholders, are in
[docs/setup.md](docs/setup.md).

## Folder map

| Path | Content |
|---|---|
| `gateway-config/` | Route A: Claude Code settings example, `.mcp.json`, Codex configs and the check script in `scripts/` |
| `ug-gateway/` | Route B: Claude Code settings example |
| `mcp-server/` | databricks-ops MCP server: `databricks_ops_server.py`, `app.yaml`, `requirements.txt`, `deploy-app.sh` |
| `skills-registry/` | Team skills in `.claude/skills/`, and `.mcp.json` for the skills registry |
| `docs/` | Guide and setup |
| `spec/` | Design specification |
| `LICENSE`, `NOTICE`, `CHANGELOG.md` | Licence, third-party parts, versions |

## Docs

- [Guide](docs/guide.md): what it does, how it works, its limits.
- [Setup](docs/setup.md): install, configure and check.
- [Specification](spec/switchboard-v1.md): the design of version 1.

## Licence

Copyright (c) 2026 Yougasundar Panneer Selvam. All rights reserved. No use without written permission. See LICENSE and NOTICE.
