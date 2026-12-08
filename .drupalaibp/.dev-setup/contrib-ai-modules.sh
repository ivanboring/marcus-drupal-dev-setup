#!/usr/bin/env bash
# Enables the AI ecosystem modules that contrib-ai-checkout.sh added. A module
# that cannot be enabled (for example one that needs other setup first) is
# reported and skipped, so the rest of the build continues.
#
# Also makes core's default_admin the admin theme: screenshots for the AI
# module are taken with it.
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
if drush theme:enable default_admin >/dev/null 2>&1 \
  && drush config:set -y system.theme admin default_admin >/dev/null 2>&1; then
  echo "contrib-ai: admin theme set to default_admin"
else
  echo "contrib-ai: could not set the admin theme to default_admin (needs Drupal 11.3 or later)."
fi
drush cache:rebuild >/dev/null
