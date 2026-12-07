---
name: drupal-video-before-after
description: Use when showing a Drupal change on video - record the same browser steps before and after a fix (or between two branches, settings or versions) on a DDEV site, and get one video that plays both and one that shows them side by side, with a step caption bar. Extends drupal-manual-video-testing; works inside the DDEV web container (ddev claude) and on the host.
---

# Drupal before/after videos

Records the **same steps twice** on a DDEV site, once on each side of a change, from the
same database state, and joins them:

- `final/before-after.mp4`: before, then after, each with a coloured badge
  (red BEFORE, green AFTER) and a caption bar for the current step;
- `final/side-by-side.mp4`: both at once, half size, lined up step by step: each step
  starts at the same moment on both sides, and the faster side holds its last frame
  until the other catches up.

It extends **drupal-manual-video-testing**
(https://github.com/ivanboring/drupal-skills), and its rules still apply: follow the
issue's own testing steps, check the Drupal and module versions, never ask for or print a
secret, use screenshots when a still says enough. What this skill adds:

| drupal-manual-video-testing | This skill |
|---|---|
| Host only (`ddev exec`, `ddev snapshot`) | Runs in the **web container**, where `ddev claude` runs, and on the host |
| Record parts by hand, then join them | Write the steps **once**; `vt side` replays them per side |
| One video in play order | One after the other, **and side by side**, lined up per step |
| `ddev snapshot` (on the host) | `drush sql:dump` snapshots in `.ddev/video-testing-snapshots/`, outside the web root |

All commands go through `vt` next to this file. Run it from the project root:

```bash
VT=.agents/skills/drupal-video-before-after/vt   # or .claude/skills/...
export VT_NAME=ai-3586091                        # the output folder name
```

## Workflow

1. **Preflight.** `$VT preflight` checks Chromium, Xvfb, ffmpeg, agent-browser and drush in
   the web container, the login (`drush uli`), and opens the site once. If tools are
   missing, it prints the Dockerfile lines to add; the user then runs `ddev restart` on the
   host.
2. **Decide what the two sides are**, and the command that switches between them. Usually
   the target branch and the fix branch of a module checkout:
   - before: `git -C web/modules/contrib/ai checkout -q 1.x`
   - after: `git -C web/modules/contrib/ai checkout -q 3586091-fix`

   A side can also be a setting (`drush config:set ...`) or a module (`drush en ...`).
3. **Set up the starting state** that both sides begin from: content, config, the module
   enabled. Then save it: `$VT snapshot save start`. Each side restores it first.
4. **Write the steps** in `<output>/steps.sh` (preflight prints the folder; it is under
   `sites/default/files/video-testing/$VT_NAME/`). It is a bash file with these helpers:

   | Helper | Does |
   |---|---|
   | `step "Text"` | Starts a new caption. Plain, short, one line. |
   | `go /path` | Opens a page of the site. |
   | `ab <command>` | Any agent-browser command on the recording browser: `click`, `fill`, `type`, `select`, `press`, `wait`, `get text`, `eval`, `snapshot -i`. |
   | `hold 1.5` | Keeps the screen still, so a result can be seen. |

   ```bash
   step "Open the AI settings"
   go /admin/config/ai/settings
   hold 1
   step "Choose EchoAI for chat and save"
   ab select 'select[name="operation__chat"]' echoai
   ab wait 1000
   ab click 'input[value="Save configuration"]'
   hold 2
   step "The settings keep EchoAI"
   ab get text '[data-drupal-messages]'
   hold 2
   ```

   Use the issue's testing steps, in order, and the same file for both sides. Find
   selectors first with `agent-browser --cdp 9222 snapshot -i` during `$VT session start`,
   or in your own agent-browser session. A step that fails stops the side; its video still
   shows how far it got.
5. **Record each side.**
   ```bash
   $VT side before --code "git -C web/modules/contrib/ai checkout -q 1.x" --title "BEFORE  1.x"
   $VT side after  --code "git -C web/modules/contrib/ai checkout -q 3586091-fix" --title "AFTER  MR !123"
   ```
   Each side restores the `start` snapshot, runs `--code`, clears caches (`--updb` also runs
   database updates), logs in with a one-time link, records the steps, and renders
   `sides/<label>.mp4`.
6. **Check the videos before you show them.** You cannot watch a video, so look at frames:
   `$VT frame before 4` and `$VT frame after 4` print PNG paths; open them. Check that
   each shows the step its caption names, and that before and after differ where the issue
   says they should. Re-record a side after fixing the steps.
7. **Compose and report.** `$VT compose` writes both final videos and prints their paths
   and URLs. Write the verdict in `<output>/result.md`: the first line PASS or FAIL, then a
   few sentences on what the steps check and what the videos show. Leave the checkout on the
   side the user expects (usually after).

## Good to know

- **Same state for both sides.** The `start` snapshot is database only. Files that a step
  uploads are not reset; give uploads unique names or delete them in the steps.
- **Login.** Each side logs in as user 1 with `drush uli`; use `--path` to land on a page.
- **URL.** The browser in the container uses `http://127.0.0.1` (set `VT_URL` for another
  host name). The final videos are also served by the site, under
  `/sites/default/files/video-testing/`.
- **Display.** vt starts Xvfb on `:99` at 1920x1080, or reuses a display that is already
  there (for example from the noVNC add-on) at its size.
- **Settings:** `VT_RES`, `VT_FPS`, `VT_DISPLAY`, `VT_CDP_PORT`, `VT_FONT`.
- **Posting.** Ask before you upload or post a video. If you post a result, end it with:
  `<em>This testing was done by AI and the video should be viewed for possible errors</em>`
