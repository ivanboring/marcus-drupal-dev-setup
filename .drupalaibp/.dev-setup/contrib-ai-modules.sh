#!/usr/bin/env bash
# Enables the AI ecosystem modules that contrib-ai-checkout.sh added. A module
# that cannot be enabled (for example one that needs other setup first) is
# reported and skipped, so the rest of the build continues.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -uo pipefail
cd /var/www/html

IFS=',' read -r -a modules <<< "${AI_ECOSYSTEM_MODULES:-}"
for module in "${modules[@]}"; do
  [[ -z "$module" ]] && continue
  [[ -d "web/modules/contrib/${module}" ]] || continue
  if drush pm:enable -y "$module" >/dev/null 2>&1; then
    echo "contrib-ai: enabled ${module}"
  else
    echo "contrib-ai: could not enable ${module}; it is checked out, enable it by hand when its requirements are met."
  fi
done
drush cache:rebuild >/dev/null
