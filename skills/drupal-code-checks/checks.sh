#!/usr/bin/env bash
# Runs Drupal code checks and tests in a DDEV project, as drupal.org's GitLab CI
# does. Works inside the web container (where `ddev claude` runs) and on the
# host (it then runs itself in the container with `ddev exec`).
#
#   checks.sh phpcs   <path>                  coding standards (the project's phpcs.xml, else CI's default: Drupal)
#   checks.sh phpstan <path>                  static analysis (the project's phpstan.neon, else CI's default: level 0)
#   checks.sh cspell  <path>                  spelling, set up as CI does (gitlab_templates' prepare-cspell.php)
#   checks.sh all     <path>                  phpcs, phpstan and cspell
#   checks.sh phpunit <test file|dir> [phpunit args]   Unit, Kernel and Functional tests
#   checks.sh fjs     <test file|dir> [phpunit args]   FunctionalJavascript tests (Chromium + chromedriver, on Xvfb)
#
# Paths are relative to the project root, e.g. web/modules/contrib/ai.
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -uo pipefail

ROOT=/var/www/html

# On the host, run this script in the web container. ddev exec joins its
# arguments into one shell string (a --filter 'a|b' would become a pipe), so
# the arguments travel in a file instead.
if [[ "${IS_DDEV_PROJECT:-}" != "true" ]]; then
  command -v ddev >/dev/null || { echo "checks.sh: needs DDEV (run it in the web container or in a DDEV project)." >&2; exit 1; }
  [[ -d .ddev ]] || { echo "checks.sh: run it from the DDEV project root." >&2; exit 1; }
  cp "${BASH_SOURCE[0]}" .ddev/.drupal-code-checks.sh
  { printf 'set --'; printf ' %q' "$@"; printf '\n'; } > .ddev/.drupal-code-checks-call.sh
  exec ddev exec bash "$ROOT/.ddev/.drupal-code-checks.sh" --call "$ROOT/.ddev/.drupal-code-checks-call.sh"
fi
if [[ "${1:-}" == "--call" ]]; then
  # shellcheck disable=SC1090
  source "$2"
fi
cd "$ROOT"

die() { echo "checks.sh: $*" >&2; exit 2; }
section() { printf '\n== %s ==\n' "$*"; }

# The defaults that drupal.org's GitLab CI uses for a project without its own
# configuration come from the gitlab_templates project.
TEMPLATES=https://git.drupalcode.org/project/gitlab_templates/-/raw/main
CACHE=/tmp/drupal-code-checks

# fetch_template <path in gitlab_templates>: prints a local copy, refreshed daily.
fetch_template() {
  local dest="$CACHE/${1//\//_}"
  mkdir -p "$CACHE"
  if [[ ! -s "$dest" || -n "$(find "$dest" -mmin +1440 2>/dev/null)" ]]; then
    curl -fsSL --max-time 30 "$TEMPLATES/$1" -o "$dest.tmp" && mv "$dest.tmp" "$dest"
  fi
  [[ -s "$dest" ]] && echo "$dest"
}

# ci_variables <path> <job>: the variables in the project's .gitlab-ci.yml (the
# global ones, then the job's own) as NAME<tab>value lines. Projects set CI
# options there, such as _CSPELL_IGNORE_PATHS, _CSPELL_WORDS or _PHPCS_EXTRA.
ci_variables() {
  [[ -f "$1/.gitlab-ci.yml" ]] || return 0
  php -r '
    require "/var/www/html/vendor/autoload.php";
    use Symfony\Component\Yaml\Yaml;
    try { $ci = Yaml::parseFile($argv[1], Yaml::PARSE_CUSTOM_TAGS); } catch (\Throwable $e) { exit(0); }
    $vars = array_merge((array) ($ci["variables"] ?? []), (array) ($ci[$argv[2]]["variables"] ?? []));
    foreach ($vars as $name => $value) {
      $value = is_array($value) ? ($value["value"] ?? "") : $value;
      if (is_scalar($value)) { echo $name, "\t", str_replace("\n", " ", (string) $value), "\n"; }
    }' "$1/.gitlab-ci.yml" "$2"
}

phpcs() {
  local path="$1" extra=""
  section "phpcs ${path}"
  extra="$(ci_variables "$path" phpcs | awk -F'\t' '$1 == "_PHPCS_EXTRA" { print $2 }')"
  if [[ -f "$path/phpcs.xml" || -f "$path/phpcs.xml.dist" || -f "$path/.phpcs.xml" || -f "$path/.phpcs.xml.dist" ]]; then
    # Like CI: the project's configuration, on the whole project folder.
    # shellcheck disable=SC2086
    (cd "$path" && "$ROOT/vendor/bin/phpcs" -s $extra .)
  else
    # CI's default (gitlab_templates assets/phpcs.xml.dist).
    # shellcheck disable=SC2086
    vendor/bin/phpcs -s --standard=Drupal \
      --extensions=engine,inc,info,install,module,php,profile,test,theme,yml \
      --ignore='*/node_modules/*,*/vendor/*' $extra "$path"
  fi
}

# missing_dev_packages <path>: the project's require-dev packages that are not
# installed. CI installs them, so without them phpstan and tests can report
# unknown classes that CI does not.
missing_dev_packages() {
  [[ -f "$1/composer.json" && -f vendor/composer/installed.json ]] || return 0
  jq -r --slurpfile installed vendor/composer/installed.json '
    ($installed[0].packages | map(.name, ((.replace // {}) | keys[]), ((.provide // {}) | keys[]))) as $have
    | (."require-dev" // {}) | to_entries[]
    | select(.key as $name | $have | index($name) | not) | "\(.key):\(.value)"' "$1/composer.json"
}

phpstan() {
  local path="$1" neon status missing
  section "phpstan ${path}"
  missing="$(missing_dev_packages "$path" | tr '\n' ' ')"
  if [[ -n "$missing" ]]; then
    echo "Note: CI also installs these require-dev packages, which are missing here, so"
    echo "'unknown class' errors may come from them: ${missing}"
    echo "To install them (ask the user first): composer require --dev ${missing}"
    echo
  fi
  if [[ -f "$path/phpstan.neon" || -f "$path/phpstan.neon.dist" ]]; then
    (cd "$path" && "$ROOT/vendor/bin/phpstan" analyse --no-progress --memory-limit=2G)
    return
  fi
  # CI's default (gitlab_templates assets/phpstan.neon), with the project's
  # phpstan-baseline.neon when it has one.
  neon="$(mktemp --suffix=.neon)"
  {
    [[ -f "$path/phpstan-baseline.neon" ]] && printf 'includes:\n  - %s\n' "$ROOT/$path/phpstan-baseline.neon"
    printf '%s\n' 'parameters:' '  level: 0' '  fileExtensions: [php, module, inc, install, theme, profile]' \
      '  reportUnmatchedIgnoredErrors: false' '  ignoreErrors:' "    - '#^Unsafe usage of new static#'"
  } > "$neon"
  vendor/bin/phpstan analyse --no-progress --memory-limit=2G -c "$neon" "$path"
  status=$?
  rm -f "$neon"
  return $status
}

cspell() {
  local path="$1" dir name work prepare base version status extra="" ci_name ci_value
  local -a ci_env=()
  section "cspell ${path}"
  # The project's own CI settings for this job (_CSPELL_IGNORE_PATHS,
  # _CSPELL_WORDS, _CSPELL_EXTRA, ...).
  while IFS=$'\t' read -r ci_name ci_value; do
    [[ "$ci_name" == _CSPELL_EXTRA ]] && { extra="$ci_value"; continue; }
    [[ "$ci_name" == _CSPELL_* ]] && ci_env+=("${ci_name}=${ci_value}")
  done < <(ci_variables "$path" cspell)
  # The real folder: cspell matches ignore patterns against real file paths,
  # and a project can be a link (web/modules/contrib/ai -> worktrees/ai/main).
  # The project name comes from the link.
  dir="$(cd "$path" && pwd -P)"
  name="$(basename "$(cd "$path" && pwd)")"
  # As the CI job does: the project's .cspell.json (else the template's), filled
  # in by the template's prepare-cspell.php (core's dictionaries, the module's
  # name parts, .cspell-project-words.txt, standard ignores), then core's cspell.
  prepare="$(fetch_template scripts/prepare-cspell.php)" && base="$(fetch_template assets/.cspell.json)" \
    || die "could not download the CSpell set-up from gitlab_templates."
  work="$(mktemp -d)"
  if [[ -f "$dir/.cspell.json" ]]; then cp "$dir/.cspell.json" "$work/cspell.json"; else cp "$base" "$work/cspell.json"; fi
  # The script reads and writes .cspell.json in the project; use a copy instead.
  sed 's#^\$cspell_filename = .\.cspell\.json.;#$cspell_filename = getenv("DCC_CSPELL_FILE");#' "$prepare" > "$work/prepare-cspell.php"
  (cd "$dir" && env _CSPELL_DICTIONARY=.cspell-project-words.txt ${ci_env[@]+"${ci_env[@]}"} \
    DCC_CSPELL_FILE="$work/cspell.json" _WEB_ROOT="$ROOT/web" CI_PROJECT_NAME="$name" \
    php "$work/prepare-cspell.php" | { grep -v '^Writing json array' || true; }) \
    || { rm -rf "$work"; die "prepare-cspell.php failed."; }
  # The copy is not in the project, so make its paths absolute.
  jq --arg dir "$dir" '.globRoot = $dir
    | .dictionaryDefinitions |= map(if (.path | startswith("/")) then . else .path = ($dir + "/" + (.path | ltrimstr("./"))) end)' \
    "$work/cspell.json" > "$work/cspell.abs.json"
  # CI runs the cspell version core's package.json asks for.
  version="$(jq -r '.devDependencies.cspell // "9"' web/core/package.json 2>/dev/null || echo 9)"
  # shellcheck disable=SC2086
  (cd "$dir" && npx --yes "cspell@${version}" -c "$work/cspell.abs.json" --show-suggestions --show-context \
    --no-progress --gitignore $extra .)
  status=$?
  rm -rf "$work"
  return $status
}

phpunit() {
  mkdir -p web/sites/simpletest/browser_output
  BROWSERTEST_OUTPUT_DIRECTORY="$ROOT/web/sites/simpletest/browser_output" \
    vendor/bin/phpunit -c phpunit.xml "$@"
}

fjs() {
  # chromedriver on port 4444 drives the system Chromium. It renders on a
  # virtual display, because some tests (the AI module's video recording ones)
  # remove --headless. The tests reach the site at SIMPLETEST_BASE_URL from
  # phpunit.xml (http://web).
  export DISPLAY="${DISPLAY:-:99}"
  if ! xdpyinfo -display "$DISPLAY" >/dev/null 2>&1; then
    command -v Xvfb >/dev/null || die "Xvfb is missing (see 'When something is missing' in SKILL.md)."
    (setsid nohup Xvfb "$DISPLAY" -screen 0 1920x1080x24 >/tmp/xvfb.log 2>&1 &)
    for _ in $(seq 1 20); do xdpyinfo -display "$DISPLAY" >/dev/null 2>&1 && break; sleep 0.25; done
  fi
  # A chromedriver started without this display cannot open a visible Chromium.
  local pid
  pid="$(pgrep -x chromedriver | head -1)"
  if [[ -n "$pid" ]] && ! tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | grep -qx "DISPLAY=$DISPLAY"; then
    kill "$pid"; sleep 1
  fi
  if ! curl -sf http://127.0.0.1:4444/status >/dev/null 2>&1; then
    command -v chromedriver >/dev/null || die "chromedriver is missing (see 'When something is missing' in SKILL.md)."
    (setsid nohup chromedriver --port=4444 --allowed-ips= --allowed-origins='*' >/tmp/chromedriver.log 2>&1 &)
    for _ in $(seq 1 20); do curl -sf http://127.0.0.1:4444/status >/dev/null 2>&1 && break; sleep 0.5; done
  fi
  MINK_DRIVER_ARGS_WEBDRIVER='["chrome", {"browserName":"chrome","goog:chromeOptions":{"binary":"/usr/bin/chromium","args":["--headless=new","--no-sandbox","--disable-dev-shm-usage","--disable-gpu","--window-size=1440,900"]}}, "http://127.0.0.1:4444"]' \
    phpunit "$@"
}

command="${1:-}"
shift || true
case "$command" in
  phpcs|phpstan|cspell)
    [[ -e "${1:-}" ]] || die "usage: checks.sh ${command} <path>"
    "$command" "$1"
    ;;
  all)
    [[ -e "${1:-}" ]] || die "usage: checks.sh all <path>"
    failed=()
    for check in phpcs phpstan cspell; do "$check" "$1" || failed+=("$check"); done
    section "summary"
    if [[ ${#failed[@]} -eq 0 ]]; then echo "phpcs, phpstan and cspell passed"; else echo "failed: ${failed[*]}"; exit 1; fi
    ;;
  phpunit|fjs)
    [[ -n "${1:-}" ]] || die "usage: checks.sh ${command} <test file|dir> [phpunit args]"
    "$command" "$@"
    ;;
  *)
    sed -n '2,15p' "${BASH_SOURCE[0]}"
    exit 2
    ;;
esac
