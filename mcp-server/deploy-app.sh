#!/usr/bin/env bash
# Deploy the databricks-ops MCP server as a Databricks App (Switchboard).
# Run from anywhere: bash ~/Documents/databricks-accelerators/switchboard/mcp-server/deploy-app.sh
# The App acts with the caller's own identity (user authorization). No token is stored.
set -euo pipefail
P="DEFAULT"
APP="databricks-ops"
cd "$(dirname "$0")"
ME="$(databricks current-user me --profile "$P" --output json | jq -r .userName)"
DEST="/Workspace/Users/$ME/apps/$APP"

echo "1/3 Upload source to $DEST"
databricks workspace mkdirs "$DEST" --profile "$P"
for f in app.yaml requirements.txt databricks_ops_server.py; do
  databricks workspace import "$DEST/$f" --file "$f" --format AUTO --overwrite --profile "$P"
done

echo "2/3 Create the App if it does not exist (scopes: sql, workspace read)"
if ! databricks apps get "$APP" --profile "$P" >/dev/null 2>&1; then
  databricks apps create --profile "$P" --json '{
    "name": "databricks-ops",
    "description": "Switchboard: read-only Databricks ops MCP server",
    "user_api_scopes": ["sql", "workspace.workspace:read"]
  }'
fi

echo "3/3 Deploy"
databricks apps deploy "$APP" --source-code-path "$DEST" --profile "$P"
databricks apps get "$APP" --profile "$P" --output json \
  | jq '{url, app: .app_status.state, compute: .compute_status.state, scopes: .user_api_scopes}'
