#!/usr/bin/env bash
# Adds the AI module and the chosen AI ecosystem modules as git checkouts, and
# lets Drupal find test modules (such as ai_test, the EchoAI provider).
#
# Runs in the web container before the installer enables its modules, with the
# answers from the install questions in the environment:
#   AI_BRANCH             the AI branch to check out (default 1.x)
#   AI_ECOSYSTEM_MODULES  comma-separated machine names
#
# Layout, for issue work with one checkout per issue (see the drupal-issue
# skill and its `issue` script):
#   worktrees/<project>/main     git clone of https://git.drupalcode.org/project/<project>.git
#   worktrees/<project>/<issue>  more clones, one per issue (made by `issue`)
#   web/modules/contrib/<project> -> ../../../worktrees/<project>/<the one the site runs>
# Composer installs each project from a path repository (a symlink), so it
# never runs git in a checkout.
#
# Each ecosystem module is cloned on its project's default branch. When that
# branch does not fit the AI version, Composer installs the newest release
# that does instead (not a git checkout). The result is listed in
# .dev-setup/checkouts.txt.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -euo pipefail
cd /var/www/html

# The exact Composer version of a git branch: 1.x and 1.6.x are numbered
# branches (1.x-dev), anything else is dev-<branch>.
branch_version() {
  if [[ "$1" =~ ^[0-9]+(\.[0-9]+)?\.x$ ]]; then echo "$1-dev"; else echo "dev-$1"; fi
}

default_branch() {
  git ls-remote --symref "https://git.drupalcode.org/project/$1.git" HEAD 2>/dev/null \
    | sed -n 's#^ref: refs/heads/\([^[:space:]]*\).*#\1#p'
}

# checkout_project <project> <branch>: clone it into worktrees/<project>/main
# and install it from there. Returns non-zero (and undoes its changes) when
# Composer cannot install that branch.
checkout_project() {
  local project="$1" branch="$2" dir="worktrees/$1/main" version
  version="$(branch_version "$branch")"
  if [[ ! -d "$dir/.git" ]]; then
    mkdir -p "worktrees/$project"
    git clone --quiet --branch "$branch" "https://git.drupalcode.org/project/${project}.git" "$dir" || return 1
  fi
  cp composer.json .dev-setup/composer.json.before-"$project"
  # The path repository goes first, so it wins over packages.drupal.org.
  jq --indent 4 --arg name "drupal/$project" --arg url "$dir" --arg version "$version" '
    .repositories = (
      [{type: "path", url: $url, options: {symlink: true, versions: {($name): $version}}}]
      + ((.repositories // []) | if type == "object" then [.[]] else . end | map(select(.url != $url)))
    )' composer.json > composer.json.tmp
  mv composer.json.tmp composer.json
  if composer require "drupal/${project}:${version}" --no-interaction -W; then
    rm -f .dev-setup/composer.json.before-"$project"
    return 0
  fi
  mv .dev-setup/composer.json.before-"$project" composer.json
  rm -rf "$dir"
  rmdir "worktrees/$project" 2>/dev/null || true
  return 1
}

ai_branch="${AI_BRANCH:-1.x}"
IFS=',' read -r -a modules <<< "${AI_ECOSYSTEM_MODULES:-}"
: > .dev-setup/checkouts.txt

echo "contrib-ai: the AI module on ${ai_branch}"
if ! checkout_project ai "$ai_branch"; then
  echo "contrib-ai: could not install the AI module from ${ai_branch}" >&2
  exit 1
fi
echo "ai: ${ai_branch} (git checkout in worktrees/ai/main)" >> .dev-setup/checkouts.txt

for module in "${modules[@]}"; do
  [[ -z "$module" ]] && continue
  branch="$(default_branch "$module")"
  if [[ -n "$branch" ]] && checkout_project "$module" "$branch"; then
    echo "${module}: ${branch} (default branch, git checkout in worktrees/${module}/main)" >> .dev-setup/checkouts.txt
  elif composer require "drupal/${module}" --no-interaction; then
    echo "${module}: $(composer show "drupal/${module}" --format=json | jq -r '.versions[0]') (a release: the default branch ${branch:-?} does not fit)" >> .dev-setup/checkouts.txt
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
  printf "\n// Added by marcus-drupal-dev-setup: lets Drupal find test modules.\n\$settings['extension_discovery_scan_tests'] = TRUE;\n" >> "$settings"
fi
