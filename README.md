# Marcus's Drupal dev setups

Three setups for the [One Line Installer](https://project.pages.drupalcode.org/one_line_installer/)
(`drupalaibp`).
Full documentation: **https://ivanboring.github.io/marcus-drupal-dev-setup/** (source in `docs/`).

| Setup | For | Config |
|---|---|---|
| **Contribute to Drupal AI** | working on the AI module and its ecosystem: point the agent at an issue to review, test or fix it | `contrib-ai` |
| **Build a Drupal website** | starting a new site with a coding agent | `site-builder` |
| **Orchestrate agents across sites** | one agent on your computer that starts, prompts and reads the agents in your DDEV sites and Coder workspaces, through [Herdr](https://herdr.dev) | `orchestrator` |

## Install

macOS or Linux (WSL2 on Windows). The installer sets up Docker and DDEV when they are
missing, then asks which setup you want:

```bash
bash <(curl -fsSL https://git.drupalcode.org/project/one_line_installer/-/raw/2.0.x/drupalaibp) git@github.com:ivanboring/marcus-drupal-dev-setup.git
```

Pick one directly, or run without questions (`--yolo` takes every default):

```bash
bash <(curl -fsSL https://git.drupalcode.org/project/one_line_installer/-/raw/2.0.x/drupalaibp) git@github.com:ivanboring/marcus-drupal-dev-setup.git --config contrib-ai --name ai-dev
bash <(curl -fsSL https://git.drupalcode.org/project/one_line_installer/-/raw/2.0.x/drupalaibp) git@github.com:ivanboring/marcus-drupal-dev-setup.git --config site-builder --name my-site --yolo
bash <(curl -fsSL https://git.drupalcode.org/project/one_line_installer/-/raw/2.0.x/drupalaibp) git@github.com:ivanboring/marcus-drupal-dev-setup.git --config orchestrator --name orchestrator
```

The `git@github.com:` address needs an SSH key in your GitHub account. Without one, use
`https://github.com/ivanboring/marcus-drupal-dev-setup` instead.

For the two Drupal setups, `cd` into the project and run `ddev claude`. The site is at
`https://<name>.ddev.site` (admin / admin).

## Both Drupal setups

- **Coding agent:** Claude Code, as a DDEV add-on in the web container (`ddev claude`),
  started in auto mode (`--permission-mode auto`), so it can work through a task alone.
  `CLAUDE.md` imports the installer's `AGENTS.md`.
- **Browser and video tools in the web container:** Chromium, chromedriver, Xvfb, ffmpeg
  and the agent-browser CLI, built into the web image before the first start.
- **Module knowledge MCP server** ([ddev-drupal-agent-module-knowledge-mcp](https://github.com/Drupal-AI/ddev-drupal-agent-module-knowledge-mcp)):
  a DDEV add-on that answers questions about some 10,000 contrib modules, set up for
  Claude Code (`.mcp.json`), OpenCode and Codex at `http://<name>.ddev.site:9130/mcp`.
- **Skills** (in `.agents/skills/`, linked from `.claude/skills/`):

  | Skill | From | Does |
  |---|---|---|
  | agent-browser | [vercel-labs/agent-browser](https://github.com/vercel-labs/agent-browser) | Drives a browser to check pages and flows |
  | drupal-code-checks | this repo | PHPUnit (Unit, Kernel, Functional, FunctionalJavascript), phpcs, phpstan and cspell, set up as drupal.org CI runs them (the project's own config and `.gitlab-ci.yml` variables, else the GitLab template defaults), and how to prove a test fails without the fix |
  | drupal-manual-video-testing | [ivanboring/drupal-skills](https://github.com/ivanboring/drupal-skills) | Manual testing of a drupal.org issue, recorded as a silent video |
  | drupal-video-before-after | this repo | Extends the one above: the same steps recorded before and after a change, joined one after the other and side by side (lined up per step), with step captions; runs in the web container too |
  | drupal-module-finder, find-skills | [ivanboring](https://github.com/ivanboring/drupal-module-finder), [vercel-labs/skills](https://github.com/vercel-labs/skills) | Find contrib modules and more skills |
  | AI Best Practices skills | [drupal/ai_best_practices](https://www.drupal.org/project/ai_best_practices) | Drupal coding, configuration, testing and GitLab guidance (the installer adds these to every Drupal build) |
  | herdr (only if you answer yes) | [herdrdev/herdr](https://herdr.dev) | Lets an agent control Herdr: panes, tabs, other agents |

- **Development tools:** `drupal/core-dev` (PHPUnit, phpcs, phpstan) and a `phpunit.xml`.
- **Question:** "Do you run your coding agents in Herdr?" (default no). Yes adds Herdr's
  skill. It only works for an agent that runs **in a Herdr pane on the host** (it needs
  Herdr's `HERDR_ENV` and socket), not for `ddev claude`, which runs in the container. To
  drive the sites' agents from Herdr, use the orchestrator setup.

## Contribute to Drupal AI

Drupal 11 with the standard profile, and these questions:

| Question | Default |
|---|---|
| AI module branch to check out | `1.x` |
| AI ecosystem modules to check out with git | `ai_agents` (choose any of 25: providers, ai_agents, ai_image_alt_text, ai_translate, ai_ckeditor, ai_validations, ai_integration_eca, the vector database providers, tool, mcp_server, canvas, ...) |
| Default AI provider | `openai` |
| OpenAI, Anthropic and Gemini API keys, Ollama URL | empty (skipped) |
| git.drupalcode.org access token | empty (git and glab then only read public data) |

- **Point it at an issue.** `ddev claude`, then "review issue 3586091 MR !371", "test
  https://www.drupal.org/project/ai/issues/3586763" or "work on issue 3586091". The
  **drupal-issue** skill reads the issue and MR, puts the MR in its own checkout,
  reproduces the bug on the target branch, tests the MR by hand in a browser (screenshots,
  before/after video), goes through 18 review checks and asks whether the change adds
  technical debt. Two things decide the verdict: a breaking change (`bc-check.sh` lists
  the candidates) and missing tests or documentation; either means needs work, never RTBC.
  It reads CI for tests and code checks instead of running them. It writes a report and a
  short comment in simple technical English to `suggestions/<project>/<issue>-<slug>/`.
  For issue work it writes the fix with tests and documentation on a local branch, plus a
  draft MR description, and pushes to the issue fork only when you ask. "Draft an issue
  about ..." checks for duplicates, reproduces, finds the cause and writes
  `suggestions/<project>/new-<slug>/issue.md` in drupal.org's template. Comments, MRs and
  new issues stay yours to post (or the orchestrator's, for new issues).
- **One checkout per issue.** The AI module and each chosen ecosystem module are git clones
  in `worktrees/<project>/main`; each issue gets another clone in
  `worktrees/<project>/<issue>` (or `<issue>-mr<iid>` for a review).
  `web/modules/contrib/<project>` is a link to the one the site runs; switch with
  `issue use <name>` / `issue use main` (`.agents/skills/drupal-issue/issue list` shows
  them). Composer installs the projects from these folders (path repositories), so it never
  touches their git state. They are clones, not `git worktree`s, so git works on them both
  in the container and on your computer.
- **glab and git, limited to issue forks.** The agent reaches git.drupalcode.org through a
  small proxy service (`gitlab-proxy`) that holds your token; the agent never sees it.
  - Reads (issues, MRs, comments, CI, `git fetch`) work everywhere.
  - Writes only reach an issue fork's repository and merge requests
    (`issue/<project>-<issue>`): `git push` to a fork branch, branch and file API calls.
  - Everything else is refused by the proxy before it reaches GitLab: comments, labels,
    MR edits and approvals, pushes to `project/*`, GraphQL mutations, MRs into other
    projects, and deleting or changing a fork.
  - Your token can do anything your account can (GitLab has no fork-only tokens), so it is
    kept out of the agent's reach: it moves from `.ddev/.env` to
    `~/.config/marcus-drupal-dev-setup/<name>/gitlab-token`, which only the proxy mounts;
    `.ddev/` is read-only inside the web container, so the agent cannot change the proxy
    or mount the token; and the project leaves out DDEV's SSH agent, so your SSH keys stay
    out too. It cannot stop a force-push to a fork branch: the skill forbids it.
  - Create the token at https://git.drupalcode.org/-/user_settings/personal_access_tokens
    with scope `api` and an expiry date. To change it later, write it to that file and run
    `ddev restart`.
- **CI's dependencies:** the `require-dev` packages of AI and of each chosen module (such
  as `token`, `tool`, `search_api` and `webform`), as drupal.org CI installs them.
- **Providers:** for each key you give, the provider module plus a Key entity that reads
  the key from `.ddev/.env`, so it is never stored in the database. EchoAI (`ai_test`), a
  test provider that answers with its input, is always enabled. To change a key later:
  edit `.ddev/.env`, run `ddev restart`, then `ddev exec bash .dev-setup/contrib-ai-providers.sh`.
- **Extra skills:** drupal-issue (this repo) and drupal-project-description (for drupal.org
  project pages, from [ivanboring/drupal-skills](https://github.com/ivanboring/drupal-skills)).
- **Enabled:** `ai`, `ai_api_explorer`, `key`, `dblog`, `ai_test`, the chosen ecosystem
  modules (when they can be enabled), and test module discovery in `settings.php`.

## Build a Drupal website

Drupal CMS, plus the design and theming skills:

- **drupal-theme** and **drupal-theme-spec** from
  [ivanboring/magoocomponentui](https://github.com/ivanboring/magoocomponentui): build a
  Drupal theme from the Magoo component catalog, from a design reference or a description;
- **create-design-md** from [ibelick/skills](https://www.ui-skills.com/skills/ibelick/create-design-md):
  writes a `DESIGN.md` from a codebase or a live site.

## Orchestrate agents across sites

A folder with an orchestrator agent that runs **on your computer**, in
[Herdr](https://herdr.dev), not in DDEV. It needs Herdr, Claude Code and jq on your
computer (the installer checks and tells you what is missing), and the `coder` CLI for
Coder workspaces.

> **Advanced use; most people don't need it.**
> - **It can be a security risk.** The site agents are sandboxed in their containers. The
>   orchestrator is not: it runs on your computer with access to your files, keys, tokens and
>   every Herdr pane, and it reads what the site agents write (which comes from issues and
>   code on the internet). A prompt injection can travel through a site agent to it. Run it in
>   Claude Code's normal permission mode (not auto mode) and read every command it asks to run.
> - **It only pays off at scale.** You can run 4 to 6 agents yourself, one pane each, with no
>   extra layer. The orchestrator adds an agent, token use and a step between you and the work.
>   Use it when you run many sites or Coder workspaces at once and have the resources for them.

```bash
herdr                 # then, in its pane:
cd orchestrator && claude
```

Ask it, for example, "which sites and agents are there?" or "review issue 3586091 MR !371
in my ai-dev site". Its **drupal-orchestrator** skill (`orc`):

| Command | Does |
|---|---|
| `orc sites [--coder]` | DDEV sites (and Coder workspaces): status, setup, URL and their agents |
| `orc start <site> [--prompt TEXT]` | starts the site, opens a Herdr workspace in it and starts `ddev claude` there, named after the site |
| `orc prompt <agent> "<text>" [--wait]`, `orc wait`, `orc read` | gives an agent a task, waits for idle, done or blocked, shows its output |
| `orc issue <site> review <issue> <mr>` / `work <issue>` / `test <issue>` | hands a contrib-ai site's agent a drupal.org issue |
| `orc stop <site>` | `ddev stop` when none of its agents is working |

| `orc draft <site> "<what>"`, `orc drafts`, `orc show-draft`, `orc create-issue <site> <draft>` | a site's agent drafts a new drupal.org issue; the orchestrator checks it and posts it |

**Locked down, no access to code.** The orchestrator folder's `.claude/settings.json` uses
Claude Code's `dontAsk` mode with one allowed command, `orc`: every other command, any read
or write outside the folder and every edit is refused (tested). `orc` only talks to agents
it started, and a site's pane closes when its Claude exits. The site agents do all research
and code work in their containers.

**Creating issues.** A contrib-ai site's agent drafts the issue (draft mode of drupal-issue:
duplicate search, reproduction, cause, `suggestions/<project>/new-<slug>/issue.md`).
`orc create-issue` posts it with a separate token (installer question; stored in
`~/.config/marcus-drupal-dev-setup/<name>/issue-token`, which only `orc` reads). It needs an
AI disclosure section, never posts a draft twice and creates at most 5 issues a day.
drupal.org blocks API uploads, so you attach screenshots by hand.

Herdr follows the agents' state (working, blocked, done) from their screens; `orc` starts
them as `exec env HERDR_AGENT=claude ddev claude`, so Herdr knows the container process is
Claude. The orchestrator never answers an agent's permission prompt: it tells you. Coder
workspaces run the same way over `coder ssh`.

## How it works

The installer reads the JSON configs in `.drupalaibp/` and runs the scripts in
`.drupalaibp/.dev-setup/` at points in its build ([config reference](https://project.pages.drupalcode.org/one_line_installer/drupalaibp-json/)):

| Script | When | Where | Setup |
|---|---|---|---|
| `dev-tooling.sh` | `before_ddev_start` | host | Drupal setups: the browser and video tools in the web image |
| `contrib-ai-tooling.sh` | `before_ddev_start` | host | contrib: glab in the web image, the fork-only GitLab proxy, the token out of `.ddev/.env`, read-only `.ddev/` in the container |
| `contrib-ai-checkout.sh` | `before_provision_from_config` | web | contrib: checkouts in `worktrees/`, path repositories, require-dev, test module discovery |
| `contrib-ai-modules.sh` | `provision_from_config_done` | web | contrib: enables the ecosystem modules |
| `contrib-ai-providers.sh` | `provision_from_config_done` | web | contrib: providers, keys and defaults |
| `knowledge-mcp.sh` | `restart_ddev_done` | web | Drupal setups: points the agents at the MCP server |
| `herdr-skill.sh` | `install_skills_done` | web | Drupal setups: the Herdr skill when you use Herdr |
| `claude-md.sh` | `write_agents_md_block_done` | host | all: `CLAUDE.md` that imports `AGENTS.md` |
| `orchestrator-lockdown.sh` | `announce_complete_done` | host | orchestrator: dontAsk settings with only `orc` allowed; moves the issue token out of `.ddev/.env` |
| `orchestrator-check.sh`, `orchestrator-done.sh` | `before_ddev_start`, `announce_complete_done` | host | orchestrator: checks the host tools; stops the folder's own DDEV project |

The scripts end up in the project's `.dev-setup/` folder, so you can run them again.

## Try a change locally

Point the installer at a checkout of this repository instead of GitHub:

```bash
bash <(curl -fsSL https://git.drupalcode.org/project/one_line_installer/-/raw/2.0.x/drupalaibp) /path/to/marcus-drupal-dev-setup --config contrib-ai
```

The skills still come from GitHub (`ivanboring/marcus-drupal-dev-setup`). To try changed
skills, copy them into a project's `.agents/skills/`.
