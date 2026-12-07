#!/usr/bin/env bash
# Checks the host tools the orchestrator needs: Herdr (required), jq, and the
# Coder CLI (only for Coder workspaces). Installs nothing.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -uo pipefail

ok() { printf '  ok      %s\n' "$*"; }
todo() { printf '  todo    %s\n' "$*"; }

echo "orchestrator: checking the host tools"
if command -v herdr >/dev/null; then ok "herdr $(herdr --version 2>/dev/null | awk '{print $2}')"
else todo "install Herdr: curl -fsSL https://herdr.dev/install.sh | sh   (or: brew install herdr)"; fi
if command -v jq >/dev/null; then ok "jq"; else todo "install jq (apt install jq / brew install jq)"; fi
if command -v claude >/dev/null; then ok "claude"
else todo "install Claude Code on the host: the orchestrator runs there, not in DDEV"; fi
if command -v coder >/dev/null; then ok "coder (Coder workspaces)"
else printf '  -       coder not found: only needed for Coder workspaces (https://coder.com/docs/install/cli)\n'; fi
exit 0
