# Draft a new issue

You write the issue; you never post it. The user, or the orchestrator with `orc
create-issue`, posts `issue.md` as it is. So the file must be complete and correct.

## 1. Is it already reported?

Search before you write anything:

```bash
glab issue list -R project/<p> --search "<2-4 key words>" --all --per-page 30
glab issue view <issue> -R project/<p>     # read the likely matches
```

Try two or three word sets (the class or function name, the error message, the UI
label). If an open issue covers it, stop: the summary is `duplicate of <issue>`, and
`issue.md` holds only what you would add to that issue as a comment. If a closed issue
fixed it, check that your checkout has the fix.

## 2. Reproduce and find the cause

`$I/issue use main` (on the branch the issue is for, usually the default branch). Follow
the steps as a user would; use EchoAI when the provider does not matter. If it does not
reproduce, stop: the summary is `cannot reproduce`, and `issue.md` says what you tried.

Then find the cause in the code: file, class, method and line on the branch you used. Say
what is wrong and why, not only where.

Screenshots of admin pages in `default_admin`, named in order
(`screenshots/01-form.png`, `02-error.png`). Look at each with Read before you use it.
No secrets or personal data in them.

## 3. Write `issue.md`

`suggestions/<project>/new-<slug>/issue.md`, where `<slug>` is 3 to 6 words of the title
in kebab case. The front matter is read by `orc create-issue`: keep its format exactly.

```markdown
---
project: ai
title: Chat explorer drops the JSON schema when the provider has no structured output
labels: category::bug, priority::normal
---
## Problem/Motivation

<What goes wrong, for whom, and why it matters. Name the class, method and file
(path on <branch>), and the cause.>

## Steps to reproduce

1. <Exact steps from a clean site, with the module and branch, the page path and the
   values you entered.>
2. ...

Expected: <...>
Actual: <...>

![The error after saving](screenshots/02-error.png)

## Proposed resolution

<The fix you would make, in one short paragraph. Name other options if there are real
ones. Say if it changes an API, config or the UI.>

## Remaining tasks

- [ ] Write a fix with a test
- [ ] Review

## AI disclosure

AI (Claude Code) reproduced this problem, found the cause and drafted this issue; I
checked it before posting.
```

- **title:** says the problem, under 100 characters, no trailing full stop.
- **labels:** `category::bug`, `category::task`, `category::feature` or `category::plan`,
  and `priority::normal` (use `minor`, `major` or `critical` only when that is clearly
  right). GitLab ignores labels you may not set.
- **project:** the drupal.org project name (`ai`, `ai_agents`, ...), as in `project/<name>`.
- **Images:** each on a line of its own, `![text](screenshots/<file>)`, linking to files in
  this folder. drupal.org's GitLab blocks uploads through the API, so `orc create-issue`
  leaves these lines out and the user attaches the files on the issue page. The text must
  still make sense without them. No other local paths.
- **Simple technical English** (the rules in references/review.md step 9): short
  sentences, common words, exact names. No guesses: what you did not check is a question.
- **Code** in fenced blocks, short. Link to lines on git.drupalcode.org
  (`https://git.drupalcode.org/project/<p>/-/blob/<branch>/<path>#L<n>`) instead of long
  pastes.

## 4. Finish

`agent-browser close`, `$I/issue use main` if you switched, then the summary line:

```
DRUPAL-ISSUE new draft: ready | suggestions/ai/new-explorer-drops-json-schema/
```
