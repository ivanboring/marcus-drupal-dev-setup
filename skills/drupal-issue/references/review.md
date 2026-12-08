# Reviewing and testing a merge request

The details behind "Review, in short" in SKILL.md. `I=.agents/skills/drupal-issue`,
`P` is the project (default `ai`), and `F=suggestions/P/<issue>-<slug>` is the review folder.

## 1. Read the issue and the MR

`$I/fetch-issue.sh <issue> [mr] P > $F/issue.txt` prints the issue, the related MRs, each
open MR's description, commits and diff, the CI jobs, and how the tests the MR adds or
changes did in CI. Comments need the GitLab token given at install (the proxy adds it); if
they could not be read, say that the review did not read them. If a file shows `EMPTY DIFF`, read it with `git diff` in the review checkout.

Collect:
- **The problem and the acceptance criteria:** they become the rows of the result table.
- **The proposed resolution,** and any task the MR leaves out: check that the reason holds.
- **The testing steps** from the MR and the issue. Follow the MR's, and cover what the
  issue adds.
- **Every factual claim in the MR description** ("a name that fits is untouched"). Check
  each one: a wrong claim is often the most useful finding.
- **Target branch, head SHA, pipeline result,** and whether the manual "test-only changes"
  job ran (it proves a new test fails without the fix).
- **Which changed tests CI ran.** `NOT RUN` means CI skipped it. On an issue branch, CI runs
  a FunctionalJavascript test only when the file has `@group <issue>`; a green pipeline
  says nothing about an untagged FJS test.

**Follow-up review** (new commits since your review): save the new output as
`issue-followup.txt`, compare the heads (`git diff <old> <new>` in the checkout after
`git fetch origin refs/merge-requests/<mr>/head --force`), then `$I/issue remove
<issue>-mr<mr>` and `$I/issue review` again. Re-check each point of the earlier comment,
code-review only what changed, add a "Follow-up review" section to `test-report.md`, and
write `issue-comment-followup.md` with one line per earlier point: fixed or not.

## 2. The checkouts

- `$I/issue list` shows what the site runs. **main** must be clean and on the MR's target
  branch: `git -C worktrees/P/main status` and `git -C worktrees/P/main switch <target>`
  if needed (then `$I/issue use main`).
- `$I/issue review <issue> <mr> --project P` builds `worktrees/P/<issue>-mr<mr>`: the
  current target with the MR merged, because that is what would land. On a conflict it
  uses the MR head: say so in the report.
- Each switch runs `drush updb` and `drush cr`. Prove which code rendered before each
  screenshot (read a string the MR changes with `agent-browser eval`): OPcache can serve
  old code for a moment.
- **Other modules or config** the testing steps need: enable them with drush, and list
  what you changed in the report.

## 3. Code review

Read each changed file whole, in the review checkout, not just the hunks:
`git -C worktrees/P/<issue>-mr<mr> diff origin/<target>...HEAD`. `grep -rn` every other
caller of a changed function, class, selector, service, hook or config key: those callers
are where regressions hide, and they go on your manual test list.

First: **does it fix the cause in the issue, not a symptom?** Compare with the proposed
resolution. Then go through every check below. Each one gets a line in the report's check
table: **OK**, **finding** (with the finding's row) or **not relevant** (say why).

| Check | Question |
|---|---|
| Backwards compatibility | Does it break existing functionality, APIs or integrations? (step 4 decides this) |
| Consistency | Does it follow established patterns in the existing codebase? Compare with the nearest similar code in the module. |
| Drupal standards | Does it follow Drupal's coding standards and best practices (dependency injection, cacheability metadata, translatable strings, config schema, render arrays, `once()` in behaviours)? Leave what phpcs, phpstan and cspell catch to CI. |
| Architecture | Is the functionality in the right place (module, service, plugin, event subscriber, form) and at the right abstraction level? |
| Reusability | Could existing functionality (in the module, its dependencies or core) be reused instead of new code? Name it. |
| Extensibility | Can other modules extend or alter it where that makes sense (events, hooks, plugins, services, alter hooks)? |
| Simplicity | Is the solution more complex than the problem needs? |
| Maintainability | Is the code easy to understand and change later? |
| Naming | Are classes, methods, variables and config keys named consistently with the module and clearly? |
| Scope | Does it solve the problem in the issue without unrelated changes? Unrelated changes belong in their own issue. |
| Security | User or provider input in `Markup::create()`, `#markup` or inline HTML without escaping; access checks on routes, controllers and forms; file access; entity queries without `accessCheck()`; keys or prompts in logs. |
| Performance | Unnecessary processing, database queries, cache misses or AI calls (an AI call costs money and time: count them). |
| Error handling | Are failures and edge cases handled: empty, null, very long and non-ASCII input, missing config, a provider that is down or returns an error? |
| Dependencies | New dependencies (Composer, modules, libraries) or tight coupling to a class that should be an interface or a service? |
| Test coverage | Is the new or changed behaviour tested, including the bug case and not just the happy path? Step 5 decides whether it is enough. |
| Documentation | Are comments, docblocks, README, help text and `*.api.php` accurate for the new behaviour? Step 5 decides whether it is enough. |
| Upgrade path | Do existing installations keep working: update hooks for stored config or schema, defaults for new settings, existing content? |
| Provider agnosticism | Does it assume a specific AI provider or model (model names, provider ids, response shapes, features only some providers have)? It should work through the AI module's abstractions. |

**Overall: does this change add technical debt or reduce it?** One or two sentences with the
reason, in the report and in the comment.

Do not run phpcs, phpstan, cspell or the tests: CI does that (step 7).

**Check each finding before you write it down:** reproduce it in the browser or with
`drush php:script`. What you could not confirm goes in as a question.
For each finding: severity (**blocking**: bug, security, breaking change, data loss;
**should fix**; **nit**, keep these few), the check it belongs to, `path:line`, what is
wrong with a concrete failing case, and a suggested fix.

## 4. Breaking changes (this decides the verdict)

A change is **breaking** when code, themes, config or sites that work today stop working,
or work differently, after the update without anyone changing them. Breaking changes are
**not allowed**: a breaking MR is never RTBC.

**Find the candidates:** `$I/bc-check.sh worktrees/P/<issue>-mr<mr> origin/<target>`. It
lists removed or changed public signatures, methods added to interfaces, renamed services,
routes, permissions and libraries, schema and default config changes, removed hooks,
events, plugin attributes, template output, JS APIs, higher requirements and removed
update hooks. Check each candidate yourself, and think about behaviour too (it cannot see
that): a changed default, different output, a setting that now means something else,
stored config or content that is read differently.

**Breaking:** anything another module, theme or site may use, unless the project marks it
`@internal`, it is `private`, the class is `final` and the change is inside it, it is in
`tests/`, or the code is new in this target and not in any release yet (`git tag --contains`
on the line's commit is empty). Typical breaks:
- a public or protected method, constant, property, class or interface removed, renamed or
  with a changed signature (parameters, types, return type) in a non-final class;
- a method added to an interface that others implement, without a base class that has it;
- a service id, route name or path, permission, library, plugin id, hook, event name or
  config key removed or renamed;
- config schema or stored config changed without an update hook, or an update hook removed;
- default behaviour of an existing setting changed, or output that themes or tests rely on;
- a higher PHP, Drupal core or major dependency version than the target branch needs.

**Not breaking:** the same change done with a BC layer: the old method or name still works
and calls the new one, marked `@deprecated` with `trigger_error(..., E_USER_DEPRECATED)`
and a change record link; a new optional parameter with a default; a new interface instead
of a changed one; an update hook for stored config.

**Write it down** in the report as `Breaking change: no`, `yes` or `unclear`, with each
break (`path:line`, who it breaks, a concrete example) and the non-breaking way to do it.
- **yes:** the verdict is **needs work (breaking change)**, whatever else is good.
- **unclear** (you cannot tell whether others use it): the verdict is **needs work
  (possible breaking change)**, with the question for the maintainers.
- **Only exception:** the MR targets a new major branch that has no stable release yet
  (for example 2.x with no `2.0.0` tag: `git tag -l '2.*'`). Breaking changes are allowed
  there; still list them in the report.

## 5. Enough tests and documentation (this also decides the verdict)

An MR needs **ample tests and documentation** for what it changes. Missing tests or
documentation is a **blocking** finding: the verdict is **needs work (missing tests)**,
**needs work (missing documentation)** or **needs work (missing tests and documentation)**.

**Tests.** List each behaviour the MR adds or changes, and for each one the test that
covers it (file and method). Judge by reading the tests and the CI results (step 7); do
not run them. Ample means:
- the bug in the issue has a test that fails without the fix (CI's "test-only changes" job
  shows it, or the test clearly asserts the broken behaviour);
- each new or changed behaviour is tested, including its error and edge cases (empty input,
  missing config, a provider error), not only the happy path;
- the right level: Unit or Kernel for logic, Functional for forms, routes and access,
  FunctionalJavascript for browser behaviour;
- assertions that would catch a regression (the exact value or text, not only "no error").
A change that cannot be tested automatically (for example pure styling): say why, and
check that the MR gives manual testing steps instead. Changes only to docs, comments or
tests need no new tests.

**Documentation.** What a developer, site builder or user needs to use or understand the
change:
- docblocks on new or changed classes, methods, hooks, events and plugin attributes, and
  they match what the code does;
- `*.api.php` for new hooks, and the module's documentation (`README.md`, `docs/`, the
  documentation site) for new features, settings, plugins or APIs;
- help text and descriptions in forms for new or changed settings;
- an update or deprecation note (change record, `@deprecated` with the link) when an API or
  behaviour changes;
- the MR description explains what changed, why, and how to test it.
Fixes with no visible or API change need no documentation beyond accurate comments.

In the report: a **test table** (behaviour, covering test, enough: yes or no) and a
**documentation table** (what needs docs, where it is, enough: yes or no). In the comment:
name each missing test or document in one sentence.

## 6. Reproduce first, then test the fix

On main (`$I/issue use main`), reproduce the problem. If it does not reproduce, report it:
the issue may be fixed already, or the steps are wrong.

**Before and after differ only by the code:**
- **Data:** create the test data once, through the UI, following the testing steps, and use
  it for both runs. Use inputs that hit the edges (long text with and without spaces,
  other file types, very short values). Or snapshot the database:
  `vt snapshot save start` / `vt snapshot restore start`.
- **Viewport and theme:** the same in both runs. Admin pages use **default_admin**, the
  admin theme for AI module screenshots. If `drush config:get system.theme admin` says
  otherwise, run `drush theme:enable default_admin && drush config:set -y system.theme admin
  default_admin` first, and say so in the report.
- **The admin sidebar** collapses at narrow widths and stays collapsed when you widen again,
  which changes the content width. Before each wide screenshot run
  `agent-browser snapshot -i | grep -i sidebar` and click "Expand sidebar" if it is there.

**Type like a person:** `agent-browser type` sends keys one by one (as Mink's `setValue()`
does); `fill` sets the whole value at once and can hide bugs in `input` handlers. Use
`fill` only for setup.

**Screen reader announcements:** before interacting, wrap `Drupal.announce` and read the
calls and `#drupal-live-announce` afterwards:
```js
window.__announced = []; const orig = Drupal.announce;
Drupal.announce = (t, p) => { window.__announced.push(t); return orig(t, p); };
```

**Measure:** `agent-browser eval` with `getBoundingClientRect()` and `getComputedStyle()`
turns "looks fine" into numbers ("64 px tall, 200 px past the card" against "34 px, inside").

**For UI changes, also check where cheap:** widths 1440, 390 and 320; keyboard (Tab, arrows,
visible focus); what screen readers read (CSS truncation does not change the accessible
name); hover-only information (`title` never shows to touch or keyboard users); the
longest real label; the other callers from step 3; without JavaScript
(`agent-browser network route "*" --abort --resource-type script`).

**Non-visual changes** (PHP APIs, config, events, messages): a `drush php:script` harness
run on main and on the MR checkout, with the output compared. For form errors, build the
form, fill a `FormState` and call `submitForm()`, as Kernel tests do.

**agent-browser pitfalls:** give `screenshot` absolute paths; `upload` ignores paths with
non-ASCII characters; wrap each `eval` in `(() => { … })()` (variables leak between calls);
`wait <selector>` times out on hidden elements (use `wait <ms>` or poll with `eval`);
`check` fails on visually hidden checkboxes (click the label); a re-uploaded file becomes
`name_0.ext` (delete earlier uploads between runs); `--full` screenshots can break the
Navigation sidebar (scroll and take viewport shots).

## 7. Tests: read CI, do not run them

Do not run phpcs, phpstan, cspell or PHPUnit for a review: CI runs them on the MR. Read
the results from `issue.txt` (step 1) and report them:
- **Pipeline failed:** name the failing job and the first error; that is needs work.
- **A new or changed test is `NOT RUN`** (for example a FunctionalJavascript test without
  `@group <issue>` on an issue branch): say so and ask for the tag.
- **Does a new test fail without the fix?** CI's manual "test-only changes" job shows this.
  If it ran and failed as expected: good. If it did not run: ask the author to run it.
- **No pipeline yet, or it is older than the head commit:** say so; do not run it yourself.

**A suggested fix:** write it in the review checkout (uncommitted), check it by hand in the
browser if the change is visible, save `git diff > $F/suggested-fix.diff`, then revert it.
Say in the report that CI has not run it.

## 8. Screenshots and video

Save in `$F/screenshots/`, numbered, with state and width:
`02-before-1440-long-name.png`, `04-after-390-long-name.png`.
- **Look at every screenshot** with Read and check it shows what you claim. Native tooltips
  never show in headless Chrome: check those through the DOM and say so.
- **Comparison images** for the comment:
  `$I/compare.sh BEFORE AFTER $F/screenshots/00-compare-1440.png --crop X0,Y0,X1,Y1 --before-label "Before (<target>)" --after-label "After (MR !<mr>)"`.
  Crop to what matters. One cropped image per finding the comment raises.
- **Video** (drupal-video-before-after skill) when the change is something you do or see:
  write the steps once, then
  `vt side before --code "$I/issue use main" --title "BEFORE <target>"` and
  `vt side after --code "$I/issue use <issue>-mr<mr>" --title "AFTER MR !<mr>"`, `vt compose`,
  check frames, and copy the final videos into `$F/`.

A change with nothing visible needs no screenshots: show before and after as command
output in the report.

## 9. Write it up

### `$F/test-report.md`, the full record

- **Header:** issue and MR links, head SHA, what it was merged onto (or "MR head, merge
  conflicted"), theme, browser, widths.
- **Result:** a one-line verdict, then `Breaking change: no | yes | unclear` with each break
  and the non-breaking way, then a table of acceptance criteria against evidence.
- **Checks:** the table of the 18 checks from step 3 (OK, finding or not relevant), and the
  technical debt answer.
- **Code review:** a table (severity, check, `path:line`, finding, suggestion).
- **Steps** to repeat it; **measurements** before and after as tables; **other places
  checked**; **further checks** (keyboard, widths, no JS).
- **Tests and documentation:** the test table and the documentation table from step 5.
- **CI:** the result per job and per new or changed test, and the test-only job.
- **Open points:** each with evidence and a suggestion (follow-up, small fix here, needs work).
- **Site state:** which checkout the site runs, modules enabled, settings changed.

### `$F/issue-comment.md`, what the user posts

Short: **under 200 words, at most three images.** List what it must say (the verdict, the
findings, one image each) and drop the rest. Write every paragraph and list item on one
line (GitLab keeps hard line breaks). Exact strings, markup and HTML entities go in
backticks. Write it in the user's voice: the user posts it after checking it.

**Simple technical English.** Many readers are not native speakers and some use
translation tools:
- short sentences, one point each; common words ("use", not "leverage"; "check", not
  "validate the correctness of");
- no idioms, jokes or figures of speech; no filler ("just", "simply", "basically");
- name the exact class, method, file or setting, and say what happens and why: "`foo()`
  returns NULL when the provider has no models, so the form shows an empty list";
- say what to change, not only what is wrong;
- the same word for the same thing every time.
Use the same style in `test-report.md`.

```markdown
I had AI test !<mr> on current <target> in <theme> and <browser>, at <widths>.

![Before and after at 1440 px](screenshots/00-compare-1440.png)

It works as described: <what the evidence shows, in one or two sentences>. <One sentence on CI: pipeline, new tests, the test-only job.>

Code: <"Looks good." or each blocking or should-fix finding, one sentence each, with `path:line`>.

Technical debt: <adds, reduces or no change, and why, in one sentence>.

<Only when breaking or unclear: "This is a breaking change: <what breaks, for whom>. <The non-breaking way, for example a deprecated BC layer>.">

<Open point, if any, in two or three sentences, with a suggestion.>

**AI Disclosure:** AI tested and reviewed this MR and drafted this comment; I checked the results.
```

- Start with "I had AI test …" ("I had AI re-test …" for a follow-up), never "I tested".
- After any sentence that points to a `suggested-fix.diff`, add: "(Note that AI generated
  code might lack context of what it tries to solve, so please only use this as an example)".
- With a video, also add: `<em>This testing was done by AI and the video should be viewed for possible errors</em>`.
- Images use relative links; tell the user to drag them into the GitLab comment box.
- Hidden findings (what a screen reader hears, an attribute): make the hidden thing visible
  in one labelled screenshot, and say which part is right and which is wrong.
- Nits stay in the report. Recommend a status (RTBC, needs work), but leave it to the
  user: never "Setting to RTBC". Any blocking finding means needs work, and so does a
  breaking change (step 4), or missing tests or documentation (step 5).

## 10. Finish

`agent-browser close`. Leave the site on the review checkout so the user can look at it.
Reply with the verdict, the findings that matter, the open points and the two file paths,
then the summary line from SKILL.md.
