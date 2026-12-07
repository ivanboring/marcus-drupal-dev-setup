#!/usr/bin/env bash
# The installer writes the agent instructions to AGENTS.md. Claude Code reads
# CLAUDE.md, so add one that imports AGENTS.md (unless the project has one).
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -euo pipefail

if [[ -f AGENTS.md && ! -e CLAUDE.md ]]; then
  printf '@AGENTS.md\n' > CLAUDE.md
  echo "claude-md: CLAUDE.md imports AGENTS.md"
fi
