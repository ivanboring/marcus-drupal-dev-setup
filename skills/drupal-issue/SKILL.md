---
name: drupal-issue
description: Use for a drupal.org issue in this DDEV contrib site - review, test or code review a merge request ("review issue 3586863", "test !2195", "autoreview", "autotest", "is this RTBC?"), or work on an issue yourself ("work on 3586868", "fix this issue", "auto work"), or draft a new issue ("draft an issue about...", "write up this bug as an issue"). Also triggers on a drupal.org issue URL or a git.drupalcode.org work_items or merge_requests URL. Covers the AI module and the ecosystem modules checked out in worktrees/. Reproduces on the target branch, tests the MR merged onto it in its own checkout, checks that the tests fail without the fix, and writes a test report plus a short comment, or a fix with a test and a draft MR description. Never posts, pushes or changes the issue.
---

# Drupal issues: review, test, work

One DDEV site, built by the contrib-ai setup. The modules you work on are git
checkouts in `worktrees/<project>/`; the site runs one of them at a time.

| Mode | When | Result |
|---|---|---|
| **Review** | an issue with an open MR: "review", "test", "autoreview", "autotest", "RTBC?" | `test-report.md` + `issue-comment.md`, site left on the MR |
| **Work** | "work on", "fix", "implement", "auto work"; or no MR yet | a branch in its own checkout, a test that fails without the fix, `notes.md` with a draft MR description |
| **Draft** | "draft an issue", "write this up as an issue"; no issue exists yet | `suggestions/<project>/new-<slug>/issue.md`, ready to post; nothing posted |

"Test" or "autotest" is a review where the browser and test parts matter most; still
read the diff. Details: [references/review.md](references/review.md),
[references/work.md](references/work.md) and [references/draft.md](references/draft.md).

## Rules

- **GitLab is read-only except issue forks.** git and `glab` reach git.drupalcode.org
  through a proxy (`gitlab-proxy`) that holds the user's token: reading works everywhere,
  writing only in an issue fork's repository (`issue/<project>-<issue>`). Comments,
  labels, status and MRs are the user's to post: write them to files instead.
- **Git:** commit only when the user asks. Push only to the issue fork, and only when the
  user (or the orchestrator's prompt) asks. Never force-push: issue forks are shared.
- **Secrets:** provider keys are in `.ddev/.env`. Never print, log or write them anywhere.
  The GitLab token is not in this container.
- **Claims:** only write what you checked. Something you could not confirm is a question,
  not a finding.
- **Unattended runs** (an orchestrator started you with a prompt): don't wait for answers
  you can decide yourself. Make the sensible choice, say it in the summary, and carry on.

## Tools

```bash
I=.agents/skills/drupal-issue            # or .claude/skills/drupal-issue
$I/fetch-issue.sh <issue> [mr] [project] # issue, MRs, diff, CI jobs and which changed tests CI ran
$I/issue list                            # checkouts per project; which one the site runs
$I/issue review <issue> <mr> [--project P] [--target BRANCH]  # worktrees/P/<issue>-mr<mr>: target + MR merged; site switches to it
$I/issue work <issue> [--project P] [--base BRANCH] [--branch NAME]  # worktrees/P/<issue> on a new branch; site switches to it
$I/issue use <name>|main [--project P]   # switch the site (runs drush updb and cr)
$I/issue remove <name> [--project P]
$I/compare.sh BEFORE.png AFTER.png OUT.png [--crop X0,Y0,X1,Y1] [--before-label T] [--after-label T]
agent-browser eval "$(cat $I/overflow.js)"  # what makes a page scroll sideways
```

The default project is `ai`. `web/modules/contrib/<project>` is a symlink to the checkout
the site runs; edit files in `worktrees/<project>/<name>/`. Other skills you use here:
**drupal-code-checks** (phpcs, phpstan, cspell, phpunit, fjs as CI runs them; for issue work only: reviews read CI),
**drupal-video-before-after** (`vt`), **agent-browser**.

**Browser.** In the web container: `agent-browser open "$(drush uli --uri=http://127.0.0.1 --no-browser)"`.
On the host: `agent-browser open "$(ddev drush uli --no-browser)"`. Use a named session
(`export AGENT_BROWSER_SESSION=issue-<n>`) and `agent-browser close` at the end.

**Test provider.** EchoAI (`ai_test`, model `echoai__gpt-test`) is enabled: free, fast and
the same every time. Use a real provider only when the issue is about one.

## Review, in short

1. **Read.** `mkdir -p suggestions/<project>/<issue>-<slug>` and save
   `$I/fetch-issue.sh <issue> "" <project> > .../issue.txt`. `NO OPEN MR`: stop and say so
   (unless the user wants you to work on it). Several open MRs and none named: ask; when
   unattended, take the newest one on the default branch and say so. Collect the problem,
   acceptance criteria, testing steps (MR's and issue's), every claim in the MR
   description, target branch, head SHA, and whether CI ran each changed test
   (`NOT RUN` lines; FunctionalJavascript tests run on issue branches only with
   `@group <issue>`).
2. **Reproduce on the target first.** `$I/issue use main` (make sure main is on the MR's
   target branch), follow the steps. If it does not reproduce, report that.
3. **Switch to the MR** with `$I/issue review <issue> <mr> --project <p>`. It merges the MR
   onto the current target; on a conflict it uses the MR head and says so: note it.
4. **Code review** the diff in context with the 18 checks in references/review.md
   (backwards compatibility, consistency, Drupal standards, architecture, reusability,
   extensibility, simplicity, maintainability, naming, scope, security, performance, error
   handling, dependencies, test coverage, documentation, upgrade path, provider
   agnosticism), and answer: does it add technical debt or reduce it? Verify each finding
   before you write it down.
   **Breaking change?** Run `$I/bc-check.sh <checkout> origin/<target>`, check each
   candidate and the behaviour, and decide `no`, `yes` or `unclear` (references/review.md
   step 4). Breaking changes are not allowed: `yes` or `unclear` means needs work, never
   RTBC (only exception: a new major branch with no stable release yet).
   **Enough tests and documentation?** List each new or changed behaviour with its test,
   and what needs documentation with where it is (references/review.md step 5). Missing
   tests or documentation means needs work.
5. **Test before and after** with the same data, viewport and steps. Measure, don't eyeball.
   Screenshots in `screenshots/`, looked at with Read before you use them.
6. **Read CI, do not run checks or tests:** the pipeline, each new or changed test
   (`NOT RUN`?), and the test-only job. CI runs phpcs, phpstan, cspell and PHPUnit.
7. **Write** `test-report.md` and `issue-comment.md` (under 200 words, simple technical
   English: short sentences, common words, exact names), see references/review.md. A video (`vt`) when the change is something you see or do.
8. **Finish:** `agent-browser close`, leave the site on the MR checkout, and end your reply
   with the summary line.

## Work, in short

`$I/issue work <issue> --project <p> --branch <issue>-<slug>`, reproduce on main, fix the
cause, add a test that fails without the fix, run the checks, write `notes.md` with a
draft MR description. Full steps in references/work.md.

## Draft, in short

Search the open and closed issues for a duplicate first (`glab issue list -R project/<p>
--search "<words>" --all`). Reproduce the problem on main with EchoAI if you can, find
the cause in the code, and take screenshots in `default_admin`. Write
`suggestions/<project>/new-<slug>/issue.md` in drupal.org's issue template, in simple
technical English, with the AI disclosure. You never post it: the user or the
orchestrator does. Full steps and the file format in references/draft.md.

## The summary line

End every run with one line that an orchestrator can read from your terminal:

```
DRUPAL-ISSUE <issue> <review|work>: <verdict> | suggestions/<project>/<issue>-<slug>/ | site runs <project>:<checkout>
```

For a draft: `DRUPAL-ISSUE new draft: <ready|duplicate of <issue>|cannot reproduce> | suggestions/<project>/new-<slug>/`

Verdicts: review `RTBC`, `needs work`, `needs work (breaking change)`,
`needs work (possible breaking change)`, `needs work (missing tests)`,
`needs work (missing documentation)`, `cannot reproduce`, `no open MR`; work
`ready for MR`, `blocked: <reason>` (also `blocked: needs a breaking change`). Example:
`DRUPAL-ISSUE 3586091 review: needs work (1 blocking) | suggestions/ai_agents/3586091-disable-agent/ | site runs ai_agents:3586091-mr371`
