# Switchboard - setup

Run the commands on the computer of the engineer. All commands use the
Databricks CLI profile `DEFAULT`.

## 1. Before you start

You need:
- A Databricks workspace with Unity AI Gateway.
- The Databricks CLI, and `jq`.
- The Unity AI Gateway CLI (`ug`). The skills config uses the name `ucode`.
- Claude Code, and Codex if you use route A for Codex.
- These objects in the workspace. This repository does not create them:
  - the model service
    `system_org_catalog.external_language_models.anthropic-chatmodel-service`
    (route A, Claude Code)
  - the model provider service
    `system_org_catalog.external_language_models.personal-openai-gpt-5-4-mini`
    (route A, Codex)
  - a subscription model provider service and a gateway token (route B)
  - the MCP services `system.ai.dbsql` and `system.ai.github`
  - the schema `skills.team_standards` (skills registry)
- The right to create a Databricks App (for the databricks-ops server).

Sign in to the CLI:

```bash
databricks auth login --profile DEFAULT
```

## 2. Placeholders

Some files hold values of one workspace. Change them for your workspace.

| Placeholder | Meaning | Files |
|---|---|---|
| `<workspace-host>` | Workspace host, for example `dbc-xxxxxxxx-xxxx.cloud.databricks.com` | `gateway-config/.mcp.json`, `gateway-config/scripts/codex-profile.toml`, `gateway-config/scripts/check-switchboard.sh`, `skills-registry/.mcp.json`, both example files |
| `<org-id>` | Workspace (org) ID, the `?o=` value in MCP service URLs and the number in the App URL | `gateway-config/.mcp.json`, `gateway-config/scripts/check-switchboard.sh` |
| `<path-to-ug>` | Absolute path of the `ug` binary, for example `/Users/<name>/.local/bin/ug` | `gateway-config/.mcp.json` |
| `<your-provider-service>` | Name of the subscription provider service | `ug-gateway/claude-settings.example.json` |
| `<your-gateway-token>` | Gateway token for route B. This is a secret. | `ug-gateway/claude-settings.example.json` |

The files in Git hold the values of the owner workspace, not the
placeholder text. Find them and replace them with your values.

## 3. Route A: Claude Code with an API-key provider

1. Go to `gateway-config/`.
2. Make the settings folder: `mkdir -p .claude`.
3. Copy the example: `cp claude-settings.example.json .claude/settings.json`.
4. In `.claude/settings.json`, replace `<workspace-host>` with your host.
5. Start Claude Code in `gateway-config/`.

## 4. Route A: Codex

1. Add the lines of `gateway-config/scripts/codex-profile.toml` to the end
   of `~/.codex/config.toml`.
2. Copy `gateway-config/scripts/codex-databricks.config.toml` to
   `~/.codex/databricks.config.toml` (Codex 0.134 and later).
3. Replace the workspace host in `~/.codex/config.toml`.
4. Start Codex: `codex --profile databricks`.

## 5. Route B: Claude Code with a subscription provider

1. Go to `ug-gateway/`.
2. Make the settings folder: `mkdir -p .claude`.
3. Copy the example: `cp claude-settings.example.json .claude/settings.json`.
4. In `.claude/settings.json`, replace `<workspace-host>`,
   `<your-provider-service>` and `<your-gateway-token>`.
5. Start Claude Code in `ug-gateway/`.

Never commit `ug-gateway/.claude/settings.json`. Git ignores it.

## 6. MCP servers

1. In `gateway-config/.mcp.json`, set the path of `ug`, the workspace
   host and the org ID.
2. Deploy the databricks-ops App (section 7) before you use
   `databricks-ops-app`.
3. Start Claude Code in `gateway-config/`. It reads `.mcp.json` and starts
   the 3 servers.

## 7. databricks-ops App

1. Run the deploy script:

```bash
bash mcp-server/deploy-app.sh
```

2. Read the App URL in the output.
3. Put that URL, with `/mcp` at the end, in `gateway-config/.mcp.json`
   (server `databricks-ops-app`).

The script uploads the App files, creates the App if it does not exist and
deploys it. It is safe to run again.

## 8. Team skills

1. Start Claude Code in `skills-registry/`. It loads the 4 skills in
   `.claude/skills/`.
2. For the skills registry, set the workspace host in
   `skills-registry/.mcp.json`.

## 9. Check the set-up

```bash
bash gateway-config/scripts/check-switchboard.sh
```

1. Set `HOST`, `APP_URL`, `ORG` and the model service names at the top of
   the script first.
2. Read the output. The script also writes it to
   `gateway-config/scripts/check-output.txt`.
3. Do not commit `check-output.txt`.
