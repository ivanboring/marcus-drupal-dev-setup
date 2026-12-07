# Working on an issue: writing the fix yourself

Use this when asked to work on, fix or implement an issue rather than review someone's MR.
`I=.agents/skills/drupal-issue`, `P` is the project (default `ai`),
`F=suggestions/P/<issue>-<slug>`, and `W=worktrees/P/<issue>` is your checkout.

The work has two parts: on a local branch (reproduce, fix, test, notes) before any MR
exists, then, once the user gives an MR, moving the work onto its branch. SKILL.md's rules
apply, and the browser, test and screenshot parts of references/review.md too.

## Rules

- Commit only when the user asks. Push only to the issue fork when the user asks (never force-push).
- Don't create the issue fork or the MR, and don't comment or change labels.

## 1. Read the issue

`mkdir -p $F && $I/fetch-issue.sh <issue> "" P > $F/issue.txt`. **`NO OPEN MR` is normal
here.** If it lists an open MR by someone else, tell the user before you start (when
unattended: stop with the summary verdict `blocked: open MR !<mr> by <user>`), because
someone may already be on it.

Collect: the problem; **every task in the proposed resolution** (each ends up done, or left
out with a reason in `notes.md`); what is out of scope; the testing steps.

## 2. Your checkout

```bash
$I/issue work <issue> --project P --branch <issue>-<short-slug>   # --base <branch> if not the default
git -C $W log --oneline -1                                        # record this base SHA in notes.md
```

The site now runs `$W`. Enable what the issue needs (`drush en ...`; `ai_api_explorer` and
`ai_test` are on already). In an AI checkout, the JSON schema editor is gitignored and only
built at release: without it the schema field is a plain textarea that never posts its
value. Build it when the issue touches it:
`(cd $W && npm run install-json-schema-editor && npm run build-json-schema-editor)`.

## 3. Understand the code before changing it

- **Read whole files,** not grep hits. **Find every caller** of what you change (`grep -rn`).
- **When was it added?** `git -C $W log --oneline -S "<symbol>" -- <file>` tells whether
  older stored data has a key.
- **Follow the data through every path** (normal and streamed responses, import, export,
  stored history): a new key has to survive each.
- **Reuse** the module's helpers, CSS classes, tokens and test helpers. New markup, CSS or
  JS is a cost the MR has to justify.

## 4. Reproduce on main first

`$I/issue use main`, reproduce with EchoAI if you can, take the "before" screenshot
(`01-before-1440-<case>.png`) and note the exact steps; the after shots repeat them. Then
`$I/issue use <issue>`. If it does not reproduce, stop and say so.

## 5. Make the change

- **Fix the cause,** and do every task in the issue.
- **Ample tests and documentation** (the bar in references/review.md step 5): a test for
  each new or changed behaviour and its error cases, docblocks, `*.api.php`, README or docs
  and form help text for what users or developers see. A reviewer would block without them.
- **No breaking changes** (see references/review.md step 4): keep old methods, names and
  config working with a deprecated BC layer, add optional parameters with defaults, and an
  update hook for stored config. Run `$I/bc-check.sh $W origin/<base>` before you finish and
  check each candidate. If the issue cannot be fixed without breaking something, stop and
  ask (unattended: verdict `blocked: needs a breaking change`, with what and why). Only a
  new major branch with no stable release yet allows breaks; list them in `notes.md`.
- **Copied logic:** if the same logic is in two paths, make both call one new method.
- **Strings:** translatable, and say what the user can do about the problem.
- **Prefer a UX that needs no new JS:** put a warning on the result it explains, not on a
  field that would need JS to follow typing.
- **Related bugs** in the same function: fix, add a test case, mention it. Bigger or out of
  scope: suggest a follow-up issue.
- **Record each design choice and its reason** in `notes.md`; list the ones the user might
  want differently as "decisions for you".

## 6. Tests

- **Where:** extend the test class that already covers the code, with its helpers.
- **What:** every case the issue names, the edge cases, and every path the data takes.
  Assert what the user sees and what is stored.
- **FunctionalJavascript:** tag with `@group <issue>` and `#[Group('<issue>')]`, or CI
  skips them on the issue branch.
- **Prove the test fails without the fix:** put back only the source files, keep the test:
  ```bash
  git -C $W stash push -- <changed source files>
  bash .agents/skills/drupal-code-checks/checks.sh phpunit web/modules/contrib/P/<path>/SomeTest.php   # expect FAIL
  git -C $W stash pop
  ```
- **Run the whole test file in the background** while you do browser checks, but **don't
  switch checkouts or stash while it runs**: the run would test the wrong code.
- **Checks:** `checks.sh all web/modules/contrib/P` so the MR arrives clean (phpcs, phpstan,
  cspell as CI runs them).
- **After every later change,** rerun the affected tests, then the whole file once more.
  Report the final numbers ("24 tests, 510 assertions") and which deprecations also show on
  main.

## 7. Browser checks and screenshots

As in references/review.md steps 6 and 8. Before and after: `$I/issue use main` and
`$I/issue use <issue>`, with the same data. After each switch, prove which code rendered
(read a string you changed with `agent-browser eval`). Comparison labels:
`--before-label "Before (<base>)" --after-label "After (local branch)"`, or `"After (MR !<mr>)"`
once there is one.

## 8. Write it down

In `$F/`:
- **`issue.txt`** from step 1.
- **`<issue>.diff`:** `git -C $W add -N . && git -C $W diff > $F/<issue>.diff` (`add -N` puts
  new files in the diff). Save it again after every change, so it matches the tested code.
- **`notes.md`:**
  - **Where:** issue link, MR link once there is one, the checkout (`$W`), branch, base SHA,
    state (uncommitted, staged, committed, pushed).
  - **What changed:** one bullet per function or file.
  - **Choices:** what you chose and why.
  - **Tests:** the new tests and what they cover; that they fail without the fix; the final
    numbers; the checks.
  - **Checked in the browser:** before and after, with measurements, and a comparison image.
  - **The draft MR description** (below).
- **`screenshots/`,** numbered.

### The draft MR description

Follow the project's template if it has one (`$W/.gitlab/merge_request_templates/Default.md`;
read it each time). The AI module's has:
- **Description:** `Closes #<issue>.`, what was wrong, what the MR changes (short bullets),
  where in the code if not obvious.
- **Testing instructions:** numbered steps any tester can follow with any model, with the
  expected result; setup a git checkout needs (such as the JSON schema editor); one line on
  the tests the MR adds.
- **Checklist:** tick only what you verified. Leave "I have performed a self-review of my own
  code" unticked: that is the user's. Docs and post-merge boxes: "none needed" with the reason.
- **AI Compliance:** keep the block and its boxes; tick **AI Generated Code** and tell the
  user to confirm it. Remove the template's HTML comments.

GitLab names an MR made from the issue `Resolve #<issue> "<title>"` with "Closes #<issue>":
remind the user to replace that description with the draft.

### The reply

What changed; how it was verified (reproduced on main, the test fails without the fix, the
full file passes, browser checks); the decisions for the user; the state ("nothing committed
or pushed"); the paths and the comparison image; then the summary line from SKILL.md. If a
test run is still going, say so and report it when it ends.

## 9. When the user gives the MR ("push to !<mr>", "stage it")

1. **Read the MR:**
   `curl -s "https://git.drupalcode.org/api/v4/projects/project%2FP/merge_requests/<mr>" | jq '{title, state, draft, source_branch, target_branch, sha}'`
   (or `glab mr view <mr> -R project/P`). Check it is open and targets the right branch.
2. **Add the issue fork as a remote.** In this container git reaches it through the
   fork-only proxy, which adds the user's token, so fetch and push both use HTTPS:
   ```bash
   git -C $W remote add P-<issue> https://git.drupalcode.org/issue/P-<issue>.git
   git -C $W fetch P-<issue>
   git -C $W rev-parse P-<issue>/<source_branch>     # compare with your base SHA
   ```
3. **Move the work onto the MR branch:**
   - **Its head equals your base SHA** (usual when the MR was just made from the issue): your
     uncommitted changes carry over: `git -C $W switch -c <source_branch> --track P-<issue>/<source_branch>`.
   - **It has other commits:** `git -C $W stash`, switch as above, `git -C $W stash pop`,
     resolve conflicts, rerun tests and checks, and tell the user what was on the branch.
4. **Has the target moved?** `git -C $W fetch -q origin <target>` and
   `git -C $W log --oneline <base>..origin/<target> -- <changed paths>`. If it touched the
   same files, tell the user and offer to rebase; don't rebase a shared branch unasked.
5. **"Stage it" means `git add`, nothing more.** Add the changed files by name, not `-A`
   (built assets such as `ui/json-schema-editor/dist` must stay out). Check that what is
   staged is what was tested: `git -C $W diff --cached | diff -q - $F/<issue>.diff`.
6. **Commit and push only when asked.** Commit if they say so; push to the fork only when
   they ask for a push (never `--force`; if the push is rejected because the branch moved,
   fetch, rebase or merge, test again, and ask first). Otherwise give them the commands:
   ```bash
   git -C worktrees/P/<issue> commit -m "Issue #<issue>: <imperative summary>"
   git -C worktrees/P/<issue> push P-<issue> <source_branch>
   ```
   No token given at install? Then the push is refused (401): the user pushes from the host.
7. **Update `notes.md`** "Where": MR link, branch, remote, state. After a push, CI starts;
   `$I/fetch-issue.sh <issue> <mr> P` later shows the pipeline and which tests ran.
