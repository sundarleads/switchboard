#!/usr/bin/env bash
# Switchboard step 1 check. Read-only. Never prints a token.
# Run: bash ~/Documents/databricks-accelerators/switchboard/gateway-config/scripts/check-switchboard.sh
set -u
PROFILE="DEFAULT"
HOST="https://dbc-49e235cf-e9db.cloud.databricks.com"
APP_URL="https://databricks-ops-885014237297240.aws.databricksapps.com/mcp"
ORG="885014237297240"
CLAUDE_MS="system_org_catalog.external_language_models.anthropic-chatmodel-service"
OPENAI_MS="system_org_catalog.external_language_models.chatbot_model_service"
OUT="$(cd "$(dirname "$0")" && pwd)/check-output.txt"
exec > >(tee "$OUT") 2>&1

sec() { echo; echo "===== $1"; }
TOKEN="$(databricks auth token --profile "$PROFILE" --output json 2>/dev/null | jq -r .access_token 2>/dev/null)"

sec "0. Tools on this Mac"
echo "date: $(date)"
for t in databricks jq ug ucode claude codex uv; do
  p="$(command -v $t 2>/dev/null)"; v=""
  [ -n "$p" ] && v="$($t --version 2>/dev/null | head -1)"
  echo "$t: ${p:-NOT FOUND} ${v}"
done
if [ -n "$TOKEN" ] && [ "$TOKEN" != "null" ]; then echo "auth token (profile $PROFILE): OK (value not shown)"; else echo "auth token: FAILED. Run: databricks auth login --profile $PROFILE"; exit 1; fi

sec "1. Route A: Claude model service through the gateway"
curl -s -o /tmp/sb_a.json -w "HTTP %{http_code}\n" "$HOST/ai-gateway/anthropic/v1/messages" \
  -H "Content-Type: application/json" -H "Authorization: Bearer $TOKEN" \
  -d "{\"model\":\"$CLAUDE_MS\",\"max_tokens\":20,\"messages\":[{\"role\":\"user\",\"content\":\"Say OK\"}]}"
jq -c '{model, text: (.content[0].text // null), error: (.error // .message // null)}' /tmp/sb_a.json 2>/dev/null || head -c 300 /tmp/sb_a.json

sec "2. Second agent: Codex route (/ai-gateway/codex/v1/responses)"
curl -s -o /tmp/sb_c.json -w "HTTP %{http_code}\n" "$HOST/ai-gateway/codex/v1/responses" \
  -H "Content-Type: application/json" -H "Authorization: Bearer $TOKEN" \
  -d "{\"model\":\"$OPENAI_MS\",\"input\":\"Say OK\",\"max_output_tokens\":20}"
jq -c '{model, status, error: (.error // .message // null)}' /tmp/sb_c.json 2>/dev/null || head -c 300 /tmp/sb_c.json
if [ -f "$HOME/.codex/config.toml" ]; then echo "\$HOME/.codex/config.toml: exists"; else echo "\$HOME/.codex/config.toml: not found"; fi

sec "3. Gateway objects (names only)"
echo "-- model services"; databricks ai-gateway list-model-services --profile $PROFILE -o json 2>&1 | jq -r '.. | objects | select(has("name")) | .name' 2>/dev/null | sort -u | head -20
echo "-- model provider services"; databricks ai-gateway list-model-provider-services --profile $PROFILE -o json 2>&1 | jq -r '.. | objects | select(has("name")) | .name' 2>/dev/null | sort -u | head -20
echo "-- mcp services"; databricks ai-gateway list-mcp-services --profile $PROFILE -o json 2>&1 | jq -r '.. | objects | select(has("name")) | .name' 2>/dev/null | sort -u | head -30
echo "-- model service fields (keys only, for limits and budgets)"; databricks ai-gateway get-model-service "$CLAUDE_MS" --profile $PROFILE -o json 2>&1 | jq -c 'keys' 2>/dev/null
echo "-- ai-gateway subcommands"; databricks ai-gateway --help 2>&1 | sed -n '/Available Commands/,/Flags/p' | head -40

mcp_tools() { # $1 label, $2 url
  local h=/tmp/sb_h.txt b=/tmp/sb_b.txt sid code
  code=$(curl -s -D $h -o $b -w "%{http_code}" -X POST "$2" -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" -H "Accept: application/json, text/event-stream" \
    -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"sb-check","version":"1"}}}')
  sid=$(grep -i '^mcp-session-id:' $h | awk '{print $2}' | tr -d '\r')
  code2=$(curl -s -o $b -w "%{http_code}" -X POST "$2" -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" -H "Accept: application/json, text/event-stream" \
    ${sid:+-H "Mcp-Session-Id: $sid"} \
    -d '{"jsonrpc":"2.0","id":2,"method":"tools/list"}')
  local n; n=$( (grep '^data:' $b | sed 's/^data: //' ; grep -Ev '^(data:|event:|id:|$)' $b) | jq -r 'select(.result) | .result.tools | length' 2>/dev/null | head -1)
  local names; names=$( (grep '^data:' $b | sed 's/^data: //' ; grep -Ev '^(data:|event:|id:|$)' $b) | jq -r 'select(.result) | [.result.tools[].name] | join(", ")' 2>/dev/null | head -1)
  echo "$1: init HTTP $code, tools/list HTTP $code2, tools=${n:-?}"
  [ -n "$names" ] && echo "   $names" | cut -c1-400
  [ -z "$n" ] && head -c 300 $b && echo
}

sec "4. MCP servers (tools/list)"
mcp_tools "system.ai.dbsql" "$HOST/ai-gateway/mcp-services/system.ai.dbsql?o=$ORG"
mcp_tools "system.ai.github" "$HOST/ai-gateway/mcp-services/system.ai.github?o=$ORG"
mcp_tools "system.ai.genie_one_mcp" "$HOST/ai-gateway/mcp-services/system.ai.genie_one_mcp?o=$ORG"
echo "-- databricks-ops App status"
databricks apps get databricks-ops --profile $PROFILE -o json 2>&1 | jq -c '{app: .app_status.state, compute: .compute_status.state, scopes: .user_api_scopes}' 2>/dev/null
mcp_tools "databricks-ops App" "$APP_URL"

sec "5. Skills registry (Unity Catalog skills)"
databricks skills --help >/dev/null 2>&1 && { echo "databricks skills: command exists"; databricks skills --help 2>&1 | sed -n '/Available Commands/,/Flags/p' | head -15; } || echo "databricks skills: no such command in this CLI"
mcp_tools "old skills URL (schema skills.team_standards)" "$HOST/ai-gateway/skills/?schema=skills.team_standards"
echo "-- schema skills.team_standards"; databricks schemas get skills.team_standards --profile $PROFILE -o json 2>&1 | jq -c '{full_name, owner}' 2>/dev/null || true

sec "6. Genie Code skills folders"
ME=$(databricks current-user me --profile $PROFILE -o json 2>/dev/null | jq -r .userName)
for p in "/Users/$ME/.assistant/skills" "/Workspace/.assistant/skills"; do
  echo "-- $p"; databricks workspace list "$p" --profile $PROFILE 2>&1 | head -10
done

sec "7. Usage table system.ai_gateway.usage"
WH=$(databricks warehouses list --profile $PROFILE -o json 2>/dev/null | jq -r '.[0].id')
echo "warehouse: ${WH:-NONE}"
runsql() {
  databricks api post /api/2.0/sql/statements --profile $PROFILE --json "{\"warehouse_id\":\"$WH\",\"wait_timeout\":\"50s\",\"statement\":\"$1\"}" 2>&1 \
  | jq -r '(.status.state), (.status.error.message // empty), ([.manifest.schema.columns[]?.name] | join(" | ")), (.result.data_array[]? | map(tostring) | join(" | "))' 2>/dev/null
}
echo "-- columns"; runsql "SELECT * FROM system.ai_gateway.usage LIMIT 0"
echo "-- rows by day (last 7)"; runsql "SELECT date(event_time) AS d, count(*) AS n, max(event_time) AS last FROM system.ai_gateway.usage GROUP BY 1 ORDER BY 1 DESC LIMIT 7"

sec "8. Personal access tokens (comment and expiry only)"
databricks tokens list --profile $PROFILE -o json 2>&1 | jq -r '.[]? | "\(.comment // "-") | created \(.creation_time/1000|todate) | expires \(if .expiry_time<=0 then "never" else (.expiry_time/1000|todate) end)"' 2>/dev/null

echo; echo "Done. Output saved to $OUT"
