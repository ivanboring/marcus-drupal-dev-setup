#!/usr/bin/env bash
# Prints what a review or issue work needs from a drupal.org issue and its merge
# requests, from git.drupalcode.org's public API (no token needed). Works in the
# DDEV web container and on the host (needs bash, curl and jq).
#
# Usage: fetch-issue.sh <issue-number> [mr-iid] [project]
#   issue-number  the issue (work item) number, e.g. 3586863
#   mr-iid        only this MR (default: every open MR related to the issue)
#   project       project/<name> or <name> (default: project/ai)
#
# Comments need a login. In the contrib-ai site, requests go through the
# fork-only GitLab proxy (GITLAB_HOST=gitlab-proxy), which adds the token you
# gave at install; this script never sees it. Elsewhere, set GITLAB_TOKEN (a
# git.drupalcode.org token, read_api is enough). The token is never printed.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -euo pipefail

ISSUE=${1:?usage: fetch-issue.sh <issue-number> [mr-iid] [project]}
ONLY_MR=${2:-}
PROJECT=${3:-project/ai}
[[ "$PROJECT" == */* ]] || PROJECT="project/$PROJECT"
NAME=${PROJECT##*/}
HOST=https://git.drupalcode.org
PROXY=''
[[ "${GITLAB_HOST:-}" == gitlab-proxy ]] && PROXY=1 && HOST=http://gitlab-proxy
API="$HOST/api/v4/projects/${PROJECT//\//%2F}"

# get <url>: JSON from the API, or null. The token, if any, travels in a header
# file, so it is not in the command line either.
get() {
  local out=''
  if [[ -n "${GITLAB_TOKEN:-}" ]]; then
    out=$(curl -sf -H @<(printf 'PRIVATE-TOKEN: %s\n' "$GITLAB_TOKEN") "$1") || out=''
  fi
  # Without a token, or when the token is refused: the public API.
  [[ -n "$out" ]] || out=$(curl -sf "$1") || out=''
  if [[ -z "$out" ]]; then echo "(request failed: $1)" >&2; echo 'null'; else printf '%s\n' "$out"; fi
}

# notes <api path>: the comments, oldest first, without system notes.
notes() {
  [[ -n "${GITLAB_TOKEN:-}${PROXY}" ]] || { echo "(comments need GITLAB_TOKEN; read them on the issue page)"; return; }
  get "$API/$1/notes?sort=asc&order_by=created_at&per_page=100" 2>/dev/null \
    | jq -r 'if . == null then "(comments could not be read: no GitLab token was given at install, or it was refused)"
      else .[] | select(.system | not) | "--- \(.author.username), \(.created_at[0:16])\n\(.body)\n" end'
}

echo "################ ISSUE #$ISSUE ($PROJECT)"
ISSUE_JSON=$(get "$API/issues/$ISSUE")
if [[ "$ISSUE_JSON" == "null" ]]; then
  echo "Issue #$ISSUE was not found in $PROJECT. Check the number and the project."
  exit 1
fi
echo "$ISSUE_JSON" | jq -r '
  "Title:   \(.title)\nState:   \(.state)\nLabels:  \(.labels | join(", "))\nAuthor:  \(.author.username)\nCreated: \(.created_at)\nUpdated: \(.updated_at)\nURL:     \(.web_url)\n\n\(.description // "")"'
echo; echo "---------------- issue comments"
notes "issues/$ISSUE"

if [[ -n "$ONLY_MR" ]]; then
  MRS=${ONLY_MR#!}
else
  echo; echo "################ RELATED MERGE REQUESTS"
  RELATED=$(get "$API/issues/$ISSUE/related_merge_requests")
  echo "$RELATED" | jq -r '(. // [])[] | "!\(.iid) [\(.state)] \(.title)\n    \(.source_branch) -> \(.target_branch), by \(.author.username), head \(.sha[0:9]), updated \(.updated_at)"'
  MRS=$(echo "$RELATED" | jq -r '(. // [])[] | select(.state == "opened") | .iid')
  if [[ -z "$MRS" ]]; then
    echo; echo "NO OPEN MR for #$ISSUE: nothing to review."
    echo "To work on it: issue work $ISSUE --project $NAME"
    exit 0
  fi
fi

for MR in $MRS; do
  echo; echo "################ MR !$MR"
  MR_JSON=$(get "$API/merge_requests/$MR")
  echo "$MR_JSON" | jq -r '
    "Title:     \(.title)\nState:     \(.state)\(if .draft then " (draft)" else "" end)\nBranch:    \(.source_branch) -> \(.target_branch)\nHead:      \(.sha)\nBase:      \(.diff_refs.base_sha // "?")\nConflicts: \(.has_conflicts)\nPipeline:  \(.head_pipeline.status // "none") \(.head_pipeline.id // "")\nURL:       \(.web_url)\n\n\(.description // "")"'
  TARGET=$(echo "$MR_JSON" | jq -r '.target_branch // empty')

  echo; echo "---------------- commits"
  get "$API/merge_requests/$MR/commits" | jq -r '(. // [])[] | "\(.short_id) \(.created_at[0:10]) \(.title)"'

  echo; echo "---------------- MR comments"
  notes "merge_requests/$MR"

  echo; echo "---------------- diff"
  # access_raw_diffs: without it GitLab leaves large diffs empty.
  CHANGES=$(get "$API/merge_requests/$MR/changes?access_raw_diffs=true")
  echo "$CHANGES" | jq -r '(.changes // [])[] | "=== \(.new_path)\(if .new_file then " (new)" elif .deleted_file then " (deleted)" else "" end)\(if (.diff // "") == "" then " (EMPTY DIFF: read it with git diff in the checkout)" else "" end)\n\(.diff)"'

  # CI: the job list and the test report are public; job logs are not.
  PIPE=$(get "$API/merge_requests/$MR/pipelines" | jq -r '(. // [])[0] // {} | "\(.id) \(.project_id)"')
  PID=${PIPE% *}; PROJ=${PIPE#* }
  if [[ "$PID" != "null" ]]; then
    echo; echo "---------------- pipeline $PID (jobs)"
    get "$HOST/api/v4/projects/$PROJ/pipelines/$PID/jobs?per_page=100" \
      | jq -r '(. // [])[] | select(.status != "skipped") | "\(.status | ascii_upcase)\t\(.name)"' | sort
    REPORT=$(get "$HOST/api/v4/projects/$PROJ/pipelines/$PID/test_report")
    echo; echo "---------------- test report"
    echo "$REPORT" | jq -r 'if . == null then "(no test report)" else "\(.total_count) tests, \(.failed_count) failed, \(.skipped_count) skipped, \(.error_count) errors" end'
    # The tests this MR adds or changes, and how they did in CI.
    for T in $(echo "$CHANGES" | jq -r '(.changes // [])[] | select(.deleted_file | not) | .new_path | select(test("Test\\.php$"))'); do
      # The full class name, as the report writes it: several modules have a
      # Functional and a FunctionalJavascript test with the same short name.
      case "$T" in tests/src/*) MODULE=$NAME ;; *) MODULE=$(basename "${T%%/tests/src/*}") ;; esac
      REST=${T#*tests/src/}
      CLASS="Drupal.Tests.$MODULE.$(echo "${REST%.php}" | tr '/' '.')"
      FOUND=$(echo "$REPORT" | jq -r --arg c "$CLASS" '(.test_suites // [])[] | select(.name == "phpunit") | .test_cases[] | select(.classname == $c) | "  \(.status | ascii_upcase) \(.name) (\(.execution_time)s)"')
      echo "$CLASS:"; echo "${FOUND:-  NOT RUN: not in the phpunit report, so CI did not run this test}"
      # On an issue branch, CI runs a FunctionalJavascript test only when it has
      # @group <issue number>.
      if [[ "$T" == *FunctionalJavascript* ]] && ! echo "$CHANGES" | jq -e --arg p "$T" --arg g "$ISSUE" '.changes[] | select(.new_path == $p) | .diff | test("@group " + $g + "|Group\\(.?" + $g)' >/dev/null; then
        echo "  NOTE: this FunctionalJavascript test does not add @group $ISSUE in the diff; check the file"
      fi
    done
    echo "$REPORT" | jq -r '(.test_suites // [])[] | select(.name == "phpunit") | .test_cases[] | select(.status == "failed" or .status == "error") | "  FAILED \(.classname) \(.name)"'
  fi
  echo; echo "To test it in this site: issue review $ISSUE $MR --project $NAME${TARGET:+ --target $TARGET}"
done
