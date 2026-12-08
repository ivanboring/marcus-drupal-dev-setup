#!/usr/bin/env bash
# Locks the orchestrator down. It runs on the host, so Claude Code's own
# permission rules are what keep it away from code:
#
# - .claude/settings.json: permission mode "dontAsk" (every tool call that
#   would ask is refused, so no reads or writes outside this folder and no
#   edits at all) and one allowed command: orc. Herdr, ddev, git and curl are
#   only reached through orc, which only talks to agents it started.
# - The GitLab token for creating issues moves out of .ddev/.env (this folder,
#   which the orchestrator can read) to
#   ~/.config/marcus-drupal-dev-setup/<project>/issue-token, which only orc
#   reads.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -euo pipefail

name="$(sed -n 's/^name:[[:space:]]*//p' .ddev/config.yaml | tr -d "\"' " | head -1)"
[[ -n "$name" ]] || name="$(basename "$PWD" | tr '[:upper:]' '[:lower:]')"

# The token.
token_dir="$HOME/.config/marcus-drupal-dev-setup/$name"
mkdir -p "$token_dir"
chmod 700 "$HOME/.config/marcus-drupal-dev-setup" "$token_dir"
token="${ISSUE_GITLAB_TOKEN:-}"
if [[ -z "$token" && -f .ddev/.env ]]; then
  token="$(sed -n 's/^ISSUE_GITLAB_TOKEN=//p' .ddev/.env | tail -1 | tr -d "\"' ")"
fi
touch "$token_dir/issue-token"
chmod 600 "$token_dir/issue-token"
if [[ -n "$token" ]]; then
  printf '%s\n' "$token" > "$token_dir/issue-token"
  echo "orchestrator: GitLab token for creating issues stored in $token_dir/issue-token"
else
  echo "orchestrator: no GitLab token; orc create-issue needs one in $token_dir/issue-token (scope api)."
fi
[[ -f .ddev/.env ]] && sed -i 's/^ISSUE_GITLAB_TOKEN=.*/ISSUE_GITLAB_TOKEN=/' .ddev/.env

# The permission rules.
mkdir -p .claude
rules='{
  "permissions": {
    "defaultMode": "dontAsk",
    "allow": [
      "Bash(.agents/skills/drupal-orchestrator/orc *)",
      "Bash(.claude/skills/drupal-orchestrator/orc *)"
    ],
    "deny": [
      "Read(~/.config/marcus-drupal-dev-setup/**)",
      "Edit(~/.config/marcus-drupal-dev-setup/**)",
      "Read(./.ddev/.env)",
      "Read(./.ddev/.env.*)"
    ]
  }
}'
if [[ -f .claude/settings.json ]]; then
  jq --argjson r "$rules" '
    .permissions.defaultMode = $r.permissions.defaultMode
    | .permissions.allow = ((.permissions.allow // []) + $r.permissions.allow | unique)
    | .permissions.deny = ((.permissions.deny // []) + $r.permissions.deny | unique)' \
    .claude/settings.json > .claude/settings.json.tmp && mv .claude/settings.json.tmp .claude/settings.json
else
  printf '%s\n' "$rules" > .claude/settings.json
fi
echo "orchestrator: Claude Code here runs in dontAsk mode and may only run orc (.claude/settings.json)."
