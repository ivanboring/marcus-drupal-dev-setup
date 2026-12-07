#!/usr/bin/env bash
# Points the coding agents at the Drupal module knowledge MCP server from the
# ddev-drupal-agent-module-knowledge-mcp add-on (about 10,000 contrib modules:
# search_modules, get_module, list_docs, read_doc, list_categories).
#
# The add-on serves it at http://<project>.ddev.site:9130/mcp. That address
# works from the host and from inside the web container (where `ddev claude`
# runs), so one project config serves both. Existing entries are kept.
#
# Runs in the web container after the add-on restart.
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -euo pipefail
cd /var/www/html

url="http://${DDEV_HOSTNAME%%,*}:9130/mcp"

# Claude Code: project-scoped .mcp.json.
[[ -f .mcp.json ]] || echo '{}' > .mcp.json
jq --arg url "$url" '.mcpServers["agent-module-docs"] = {type: "http", url: $url}' .mcp.json > .mcp.json.tmp
mv .mcp.json.tmp .mcp.json

# OpenCode.
[[ -f opencode.json ]] || echo '{}' > opencode.json
jq --arg url "$url" '.mcp["agent-module-docs"] = {type: "remote", url: $url, enabled: true}' opencode.json > opencode.json.tmp
mv opencode.json.tmp opencode.json

# Codex.
mkdir -p .codex
if ! grep -q '^\[mcp_servers.agent-module-docs\]' .codex/config.toml 2>/dev/null; then
  printf '\n[mcp_servers.agent-module-docs]\nurl = "%s"\n' "$url" >> .codex/config.toml
fi

if curl -fsS -o /dev/null -X POST -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
  --data '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"drupal-dev-setups","version":"1"}}}' "$url"; then
  echo "knowledge-mcp: agent-module-docs answers at ${url}"
else
  echo "knowledge-mcp: agent-module-docs is configured at ${url}, but did not answer yet (it may still be loading its database)."
fi
