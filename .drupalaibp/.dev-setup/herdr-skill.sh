#!/usr/bin/env bash
# Adds Herdr's agent skill (https://herdr.dev, herdrdev/herdr) to the project
# when the user said they run their coding agents in Herdr (USES_HERDR=yes).
#
# The skill controls Herdr through the herdr CLI and the session socket, which
# Herdr gives only to processes in its own panes (HERDR_ENV=1). So it works for
# an agent started on the host in a Herdr pane. `ddev claude` runs the agent in
# the web container, where Herdr cannot be reached; the skill then says so and
# does nothing.
#
# Runs in the web container after the installer has added the other skills.
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -euo pipefail
cd /var/www/html

[[ "${USES_HERDR:-no}" == "yes" ]] || exit 0

npx --yes skills add herdrdev/herdr --skill herdr -a universal -y --copy
echo "herdr: added the herdr skill (.agents/skills/herdr). Start your agent in a Herdr pane on the host to use it."
