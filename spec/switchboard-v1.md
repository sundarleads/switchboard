# Switchboard - design specification (version 1)

This file describes the current design of Switchboard. Switchboard is a
set-up pattern. It connects AI coding agents (Claude Code and Codex) to a
Databricks workspace through Databricks features: Unity AI Gateway, MCP
services, a Databricks App and Unity Catalog skills. The repository holds
the configs, the scripts and one MCP server for this pattern.

## 1. Parts

| Folder | Part | Content |
|---|---|---|
| `gateway-config/` | Route A: API-key provider | Claude Code and Codex configs, MCP client config, check script |
| `ug-gateway/` | Route B: subscription provider | Claude Code config for a subscription provider service |
| `mcp-server/` | databricks-ops MCP server | Read-only Databricks App for workspace, jobs and compute |
| `skills-registry/` | Team skills | 4 coding standards as Claude Code skills, and an MCP client config for the skills registry |

## 2. Model routes

All model calls go through Unity AI Gateway on the workspace host. The
agent never calls the model provider directly.

### 2.1 Route A: Claude Code with an API-key provider (`gateway-config/`)

| Setting | Value |
|---|---|
| Base URL | `https://<workspace-host>/ai-gateway/anthropic` |
| Model | `system_org_catalog.external_language_models.anthropic-chatmodel-service` (model service) |
| Authentication | `apiKeyHelper`: `databricks auth token --profile DEFAULT --output json`, then `jq -r .access_token` |
| Token refresh | `CLAUDE_CODE_API_KEY_HELPER_TTL_MS = 900000` (15 minutes) |

The settings file stores no token. Claude Code runs the helper and gets a
new OAuth token from the Databricks CLI.

### 2.2 Route A: Codex (`gateway-config/scripts/`)

| Setting | Value |
|---|---|
| Provider | `[model_providers.databricks]` in `~/.codex/config.toml` |
| Base URL | `https://<workspace-host>/ai-gateway/codex/v1` |
| Wire API | `responses` |
| Header | `Databricks-Model-Provider-Service: system_org_catalog.external_language_models.personal-openai-gpt-5-4-mini` |
| Model | `gpt-5.4-mini` (profile file `~/.codex/databricks.config.toml`) |
| Authentication | command `databricks auth token --profile DEFAULT --output json`, then `jq -r '.access_token'` |
| Token refresh | `refresh_interval_ms = 900000`, `timeout_ms = 5000` |

Design decisions:
- The auth command uses `--profile DEFAULT`, not `--host`. When two CLI
  profiles share one host, `--host` opens a picker and fails.
- The provider is a named profile (`codex --profile databricks`), so the
  normal Codex set-up does not change.

### 2.3 Route B: Claude Code with a subscription provider (`ug-gateway/`)

| Setting | Value |
|---|---|
| `ANTHROPIC_BASE_URL` | `https://<workspace-host>/ai-gateway/anthropic` |
| `ANTHROPIC_MODEL` | `claude-opus-5-5` |
| `CLAUDE_CODE_USE_GATEWAY` | `1` |
| `ANTHROPIC_CUSTOM_HEADERS` | `Databricks-Model-Provider-Service: <provider service>` and `X-Databricks-AI-Gateway-Token: <gateway token>` |

This route sends a gateway token in a header. The token is a secret. It is
only in `ug-gateway/.claude/settings.json`, which Git ignores. The
repository keeps `ug-gateway/claude-settings.example.json` with
placeholders.

## 3. MCP servers

The agents connect to MCP servers through the Unity AI Gateway CLI:
`ug mcp-proxy --url <url> --profile DEFAULT`. The proxy adds the
Databricks authentication. The config is `gateway-config/.mcp.json`.

| Name | URL | Content |
|---|---|---|
| `databricks-dbsql` | `https://<workspace-host>/ai-gateway/mcp-services/system.ai.dbsql?o=<org-id>` | Managed MCP service: SQL and catalog browsing |
| `databricks-github` | `https://<workspace-host>/ai-gateway/mcp-services/system.ai.github?o=<org-id>` | Managed MCP service: GitHub |
| `databricks-ops-app` | `https://databricks-ops-<org-id>.aws.databricksapps.com/mcp` (with `--host https://<workspace-host>`) | The databricks-ops App (section 4) |

The `command` field holds the absolute path of the `ug` binary on the
user's computer (for example `/Users/<name>/.local/bin/ug`).

## 4. databricks-ops MCP server (`mcp-server/`)

### 4.1 Runtime

| Item | Value |
|---|---|
| Program | `databricks_ops_server.py` (FastMCP server name `databricks`) |
| Start command | `python databricks_ops_server.py` (`app.yaml`) |
| Transport | Streamable HTTP at `/mcp` on `0.0.0.0`, stateless |
| Port | `DATABRICKS_APP_PORT` (default 8000) |
| Packages | `fastmcp==3.4.11`, `databricks-sdk==0.156.0` |
| App name | `databricks-ops` |
| User API scopes | `sql`, `workspace.workspace:read` |

### 4.2 Authentication

- The App uses Databricks Apps user authorization.
- Each request uses its own `x-forwarded-access-token`. The server makes a
  new `WorkspaceClient(host=DATABRICKS_HOST, token=..., auth_type="pat")`
  for each call. `auth_type="pat"` selects bearer-token authentication, also
  when Apps injects service principal credentials.
- There is no service principal fallback. A request without the header
  fails with `PermissionError`.
- `DATABRICKS_HOST` must be set (Databricks Apps sets it).

### 4.3 Tools

| Group | Tool | What it returns |
|---|---|---|
| Workspace | `list_workspace(path="/")` | One level of a folder: path, type, language, extension |
| Workspace | `list_workspace_tree(path="/", max_depth=5)` | All objects under a folder. A folder that cannot be read is reported in place. |
| Workspace | `get_notebook(path, export_format="SOURCE")` | Notebook source as text (`JUPYTER` gives .ipynb JSON with outputs) |
| Workspace | `get_file(path)` | A non-notebook workspace file as text |
| Workspace | `download_notebook(path, dest, export_format="SOURCE")` | Saves one object to a folder on the App server, with the correct extension |
| Workspace | `download_folder(source_path, dest, export_format="SOURCE", include_extensions=None)` | Saves a folder tree on the App server. Failures are listed, not raised. |
| Jobs | `list_jobs(limit=50)` | job_id, name, creator |
| Jobs | `get_job(job_id)` | The full job definition |
| Jobs | `list_job_runs(job_id, limit=20)` | Recent runs: state, result, start time, duration |
| Compute | `list_clusters()` | All-purpose clusters: state, node type, runtime, workers |
| Compute | `get_cluster(cluster_id)` | The full cluster configuration |
| Compute | `list_warehouses()` | SQL warehouses: id, name, state, size |

Rules in the code:
- No tool changes a Databricks object.
- SQL and catalog browsing are not in this server. The managed
  `system.ai.dbsql` service covers them.
- `download_notebook` refuses to write outside the `dest` folder.
- The notebook extension comes from the language (`.py`, `.sql`, `.scala`,
  `.r`). The match is a substring match, because the SDK enum can print as
  `SQL` or `Language.SQL`.

### 4.4 Deploy (`deploy-app.sh`)

1. Upload `app.yaml`, `requirements.txt` and `databricks_ops_server.py` to
   `/Workspace/Users/<user>/apps/databricks-ops`.
2. Create the App if it does not exist, with the user API scopes in 4.1.
3. Deploy the App from that folder and show its URL and state.

## 5. Team skills (`skills-registry/`)

| Skill | Scope |
|---|---|
| `uc-object-naming` | Names of Unity Catalog objects: catalogs, schemas, tables, views, columns, volumes, functions, models. Each rule can be checked from `information_schema`. |
| `sql-script-style` | How SQL is written: casing, layout, aliases, joins, CTEs, DDL, MERGE, comments, parameters. Checked at review time. |
| `pyspark-code-style` | Python and PySpark code: identifiers, DataFrames, functions, imports, column references, widgets, error handling, notebook structure. |
| `workflow-asset-naming` | Assets outside Unity Catalog: workspace folders, notebooks, jobs, tasks, pipelines, compute, endpoints, Apps, secret scopes, bundles, Git, tags. |

- The skills are in `skills-registry/.claude/skills/<name>/SKILL.md`. Claude
  Code loads them when it runs in `skills-registry/`.
- The skills refer to each other. For example, `pyspark-code-style` sends
  object names to `uc-object-naming`.
- `skills-registry/.mcp.json` connects `databricks-skill-registry` to
  `https://<workspace-host>/ai-gateway/skills/?schema=skills.team_standards`
  with `ucode mcp-proxy`. The URL names the Unity Catalog schema
  `skills.team_standards`, which holds the registered skills.

## 6. Check script (`gateway-config/scripts/check-switchboard.sh`)

The script is read only. It never prints a token. It writes its output to
`gateway-config/scripts/check-output.txt`.

| Section | Check |
|---|---|
| 0 | Tools on the computer: databricks, jq, ug, ucode, claude, codex, uv. Gets a token for the profile. |
| 1 | Route A: one message to the Claude model service through `/ai-gateway/anthropic/v1/messages` |
| 2 | Codex route: one request to `/ai-gateway/codex/v1/responses` |
| 3 | Gateway objects (names only): model services, model provider services, MCP services |
| 4 | MCP `tools/list` on `system.ai.dbsql`, `system.ai.github`, `system.ai.genie_one_mcp` and the databricks-ops App, plus the App status |
| 5 | Skills registry: the `databricks skills` command, the skills URL and the schema `skills.team_standards` |
| 6 | Genie Code skills folders (`/Users/<user>/.assistant/skills`, `/Workspace/.assistant/skills`) |
| 7 | Columns and recent rows of `system.ai_gateway.usage` |
| 8 | Personal access tokens: comment and expiry only |

The script sets `HOST`, `APP_URL`, `ORG` and the model service names at
the top. Change them for another workspace.

## 7. Security design

- Route A and the MCP proxy store no token. They get a short-lived token
  from the Databricks CLI profile.
- Route B needs a gateway token. Keep it only in the git-ignored
  `ug-gateway/.claude/settings.json`.
- Git ignores `gateway-config/.claude/` and `ug-gateway/.claude/`. The
  repository keeps example files with placeholders.
- Git ignores all `.claude/settings.local.json` files.
- The databricks-ops App acts with the identity of the caller. It has no
  service principal fallback and no tool that changes Databricks objects.
- Unity AI Gateway records each model call in `system.ai_gateway.usage`.
