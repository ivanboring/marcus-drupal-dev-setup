#!/usr/bin/env bash
# Lists places where a change may break backwards compatibility (BC): what
# other modules, sites or custom code may rely on. It only finds candidates;
# check each one (is it @internal, private, in a final class, in tests?).
#
#   bc-check.sh <checkout> [base-ref]
#
# base-ref defaults to the merge base with origin/<the checkout's target>:
# pass origin/1.x (for example) to be sure. Works in the web container and on
# the host. Exit 0 always; read the output.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -euo pipefail

dir="${1:?usage: bc-check.sh <checkout> [base-ref]}"
base="${2:-}"
cd "$dir"
if [[ -z "$base" ]]; then
  base="$(git rev-parse --abbrev-ref '@{upstream}' 2>/dev/null || echo origin/HEAD)"
fi
mb="$(git merge-base "$base" HEAD)"
diff_of() { git diff "$mb" HEAD -- "$@"; }

section() {
  local title="$1" out="$2"
  [[ -n "$out" ]] || return 0
  printf '\n== %s\n%s\n' "$title" "$out"
  found=1
}
found=0

echo "bc-check: $(git rev-parse --short HEAD) against $base (merge base $(git rev-parse --short "$mb"))"

# PHP: removed or changed public/protected methods, constants and properties.
# A signature that changed shows as a removed line plus an added line.
php_removed="$(diff_of '*.php' ':!tests/' ':!*/tests/*' \
  | grep -E '^-[[:space:]]*((abstract|final|static|public|protected)[[:space:]]+)*(public|protected)[[:space:]]+(static[[:space:]]+)?(function|const|[?A-Za-z\\|]+[[:space:]]+\$|\$)' \
  | grep -vE '^---' || true)"
section "PHP: removed or changed public/protected members (a changed signature shows its old line)" "$php_removed"

# Interfaces and abstract classes that gained methods: implementations break.
iface="$(git diff "$mb" HEAD --name-only -- '*.php' ':!tests/' ':!*/tests/*' | while read -r f; do
  [[ -f "$f" ]] || continue
  if grep -qE '^[[:space:]]*(interface|abstract class)[[:space:]]' "$f"; then
    diff_of "$f" | grep -E '^\+[[:space:]]*(public|protected|abstract)[^=]*function' | sed "s#^#$f: #"
  fi
done || true)"
section "Methods added to interfaces or abstract classes (implementations elsewhere must add them)" "$iface"

# Removed or renamed classes, files and @internal markers.
files="$(git diff "$mb" HEAD --name-status -- '*.php' '*.yml' '*.twig' '*.js' ':!tests/' ':!*/tests/*' | grep -E '^(D|R)' || true)"
section "Deleted or renamed files" "$files"

# YAML: services, routes, permissions, libraries, plugins, schema, install config.
yml="$(diff_of '*.services.yml' '*.routing.yml' '*.permissions.yml' '*.libraries.yml' '*.links.*.yml' '*.info.yml' \
  | grep -E '^-[^-]' \
  | grep -E '^- {0,2}[^ #-][^:]*:[[:space:]]*$|^-[[:space:]]+(class|arguments|path|requirements|dependencies|core_version_requirement|php|_permission|_access)' || true)"
section "YAML: removed or changed service ids, routes, permissions, libraries, requirements" "$yml"

schema="$(diff_of 'config/schema/*' 'config/install/*' 'config/optional/*' | grep -E '^-[^-]' || true)"
section "Config schema and default config: removed or changed lines (stored config on sites needs an update hook)" "$schema"

# Hooks, events, plugin attributes and annotations.
hooks="$(diff_of '*.api.php' '*.module' '*.php' ':!tests/' ':!*/tests/*' \
  | grep -E '^-.*(function hook_|#\[Hook\(|const [A-Z_]+ = .[a-z_.]+\.|#\[[A-Z][A-Za-z]+\(|@[A-Z][A-Za-z]+\()' || true)"
section "Hooks, event names, plugin attributes or annotations: removed or changed" "$hooks"

# Twig templates: removed variables, JS: removed Drupal.* APIs or behaviours.
twig="$(diff_of '*.twig' | grep -E '^-.*\{\{|^-.*\{%' || true)"
section "Twig templates: removed or changed output (themes may override these templates)" "$twig"
js="$(diff_of '*.js' ':!*.min.js' ':!**/dist/**' ':!tests/' | grep -E '^-.*Drupal\.[A-Za-z_.]+[[:space:]]*=|^-.*Drupal\.behaviors\.' || true)"
section "JavaScript: removed or changed Drupal.* APIs or behaviours" "$js"

# composer.json: higher PHP or core, new or bumped required packages.
composer="$(diff_of composer.json | grep -E '^[-+][[:space:]]*"(php|drupal/core|[a-z0-9_.-]+/[a-z0-9_.-]+)"' || true)"
section "composer.json requirements (a higher PHP, core or major version breaks sites)" "$composer"

# Update hooks removed or renumbered.
updates="$(diff_of '*.install' '*.post_update.php' | grep -E '^-.*function [a-z0-9_]+_(update_[0-9]+|post_update_)' || true)"
section "Update hooks removed or renamed (sites that ran them, or not, get out of step)" "$updates"

# Deprecations added: the good way to change an API.
deprecated="$(diff_of '*.php' | grep -E '^\+.*(@deprecated|trigger_error\(.*E_USER_DEPRECATED)' || true)"
section "Deprecations added (good: the old way still works for now)" "$deprecated"

if [[ $found -eq 0 ]]; then
  echo "No candidates found. Still check behaviour changes: changed defaults, output or meaning of existing settings."
fi
