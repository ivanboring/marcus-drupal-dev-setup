#!/usr/bin/env bash
# Adds the AI module and the chosen AI ecosystem modules as git checkouts, and
# lets Drupal find test modules (such as ai_test, the EchoAI provider).
#
# Runs in the web container before the installer enables its modules, with the
# answers from the install questions in the environment:
#   AI_BRANCH             the AI branch to check out (default 1.x)
#   AI_ECOSYSTEM_MODULES  comma-separated machine names
#
# Each ecosystem module is required on its project's default branch. When that
# branch does not fit the installed AI version, Composer picks the newest
# version that does; it is still a git checkout. The result is listed in
# .dev-setup/checkouts.txt.
#
# Part of https://github.com/ivanboring/drupal-dev-setups
set -euo pipefail
cd /var/www/html

# Composer version constraint for a git branch: 1.x and 1.6.x are numbered
# branches (1.x-dev), anything else is dev-<branch>.
branch_constraint() {
  if [[ "$1" =~ ^[0-9]+(\.[0-9]+)?\.x$ ]]; then echo "$1-dev"; else echo "dev-$1"; fi
}

ai_branch="${AI_BRANCH:-1.x}"
IFS=',' read -r -a modules <<< "${AI_ECOSYSTEM_MODULES:-}"

# Install these from git. preferred-install patterns are matched in order, so
# the catch-all "*" goes last. (composer config cannot set this object in
# order, so composer.json is edited directly.)
preferred='{"drupal/ai":"source"'
for module in "${modules[@]}"; do
  [[ -n "$module" ]] && preferred+=",\"drupal/${module}\":\"source\""
done
preferred+=',"*":"dist"}'
jq --indent 4 --argjson preferred "$preferred" '.config["preferred-install"] = $preferred' composer.json > composer.json.tmp
mv composer.json.tmp composer.json

echo "contrib-ai: the AI module on ${ai_branch}"
composer require "drupal/ai:$(branch_constraint "$ai_branch")" --no-interaction -W

: > .dev-setup/checkouts.txt
for module in "${modules[@]}"; do
  [[ -z "$module" ]] && continue
  default_branch="$(git ls-remote --symref "https://git.drupalcode.org/project/${module}.git" HEAD 2>/dev/null \
    | sed -n 's#^ref: refs/heads/\([^[:space:]]*\).*#\1#p')"
  if [[ -n "$default_branch" ]] && composer require "drupal/${module}:$(branch_constraint "$default_branch")" --no-interaction; then
    echo "${module}: ${default_branch} (default branch)" >> .dev-setup/checkouts.txt
  elif composer require "drupal/${module}" --no-interaction; then
    echo "${module}: $(composer show "drupal/${module}" --format=json | jq -r '.versions[0]') (the default branch ${default_branch:-?} does not fit)" >> .dev-setup/checkouts.txt
  else
    echo "${module}: not installed (no version fits AI ${ai_branch})" >> .dev-setup/checkouts.txt
  fi
done

# drupal.org CI installs each project's require-dev packages (optional
# integrations such as token, tool and search_api), and the tests and phpstan
# need them. Install the ones that are missing.
dev_packages=()
for project in ai "${modules[@]}"; do
  [[ -n "$project" && -f "web/modules/contrib/${project}/composer.json" ]] || continue
  while IFS= read -r spec; do
    [[ " ${dev_packages[*]} " == *" ${spec%%:*}:"* ]] || dev_packages+=("$spec")
  done < <(jq -r --slurpfile installed vendor/composer/installed.json '
    ($installed[0].packages | map(.name, ((.replace // {}) | keys[]), ((.provide // {}) | keys[]))) as $have
    | (."require-dev" // {}) | to_entries[]
    | select(.key as $name | $have | index($name) | not) | "\(.key):\(.value)"' \
    "web/modules/contrib/${project}/composer.json")
done
if [[ ${#dev_packages[@]} -gt 0 ]]; then
  echo "contrib-ai: require-dev packages, as on drupal.org CI: ${dev_packages[*]}"
  if ! composer require --dev --no-interaction -W "${dev_packages[@]}"; then
    for spec in "${dev_packages[@]}"; do
      composer require --dev --no-interaction -W "$spec" \
        || echo "require-dev ${spec}: could not be installed" >> .dev-setup/checkouts.txt
    done
  fi
fi
cat .dev-setup/checkouts.txt

# Test modules, such as ai_test (EchoAI), are only found with this setting.
settings=web/sites/default/settings.php
if ! grep -q "extension_discovery_scan_tests" "$settings"; then
  chmod u+w web/sites/default "$settings"
  printf "\n// Added by drupal-dev-setups: lets Drupal find test modules.\n\$settings['extension_discovery_scan_tests'] = TRUE;\n" >> "$settings"
fi
