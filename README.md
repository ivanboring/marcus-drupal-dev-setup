# Drupal dev setups

Two setups for the [One Line Installer](https://project.pages.drupalcode.org/one_line_installer/)
(`drupalaibp`). Each builds a DDEV project with a Drupal site, a coding agent (Claude Code
in the web container, `ddev claude`), agent skills, and the tools the skills need:

| Setup | For | Config |
|---|---|---|
| **Contribute to Drupal AI** | working on the AI module and its ecosystem | `.drupalaibp/contrib-ai.json` |
| **Build a Drupal website** | starting a new site with a coding agent | `.drupalaibp/site-builder.json` |

## Install

macOS or Linux (WSL2 on Windows). The installer sets up Docker and DDEV when they are
missing, then asks which setup you want:

```bash
bash <(curl -fsSL https://aibp.drupalstarforge.ai/install.sh) https://github.com/ivanboring/drupal-dev-setups
```

Pick one directly, or run without questions (`--yolo` takes every default):

```bash
bash <(curl -fsSL https://aibp.drupalstarforge.ai/install.sh) https://github.com/ivanboring/drupal-dev-setups --config contrib-ai --name ai-dev
bash <(curl -fsSL https://aibp.drupalstarforge.ai/install.sh) https://github.com/ivanboring/drupal-dev-setups --config site-builder --name my-site --yolo
```

Then `cd` into the project and run `ddev claude`. The site is at `https://<name>.ddev.site`
(admin / admin).

## Both setups

- **Coding agent:** Claude Code, as a DDEV add-on in the web container (`ddev claude`).
  It may not run `git push` or `ssh` (the installer's deny list): you push.
- **Browser and video tools in the web container:** Chromium, chromedriver, Xvfb, ffmpeg
  and the agent-browser CLI, built into the web image before the first start
  (`.ddev/web-build/Dockerfile.dev-tooling`, `.ddev/config.dev-tooling.yaml`).
- **Skills** (in `.agents/skills/`, linked from `.claude/skills/`):

  | Skill | From | Does |
  |---|---|---|
  | agent-browser | [vercel-labs/agent-browser](https://github.com/vercel-labs/agent-browser) | Drives a browser to check pages and flows |
  | drupal-code-checks | this repo | PHPUnit (Unit, Kernel, Functional, FunctionalJavascript), phpcs, phpstan and cspell, set up as drupal.org CI runs them (the project's own config and `.gitlab-ci.yml` variables, else the GitLab template defaults), and how to prove a test fails without the fix |
  | drupal-manual-video-testing | [ivanboring/drupal-skills](https://github.com/ivanboring/drupal-skills) | Manual testing of a drupal.org issue, recorded as a silent video |
  | drupal-video-before-after | this repo | Extends the one above: the same steps recorded before and after a change, joined one after the other and side by side (lined up per step), with step captions; runs in the web container too |
  | drupal-module-finder, find-skills | [ivanboring](https://github.com/ivanboring/drupal-module-finder), [vercel-labs/skills](https://github.com/vercel-labs/skills) | Find contrib modules and more skills |
  | AI Best Practices skills | [drupal/ai_best_practices](https://www.drupal.org/project/ai_best_practices) | Drupal coding, configuration, testing and GitLab guidance (the installer adds these to every Drupal build) |
  | herdr (only if you answer yes) | [herdrdev/herdr](https://herdr.dev) | Lets an agent control [Herdr](https://herdr.dev): panes, tabs, other agents |

- **Development tools:** `drupal/core-dev` (PHPUnit, phpcs, phpstan) and a `phpunit.xml`,
  from the installer.
- **Question:** "Do you run your coding agents in Herdr?" (default no). Yes adds Herdr's
  agent skill. It only works for an agent that runs **in a Herdr pane on the host** (it
  needs Herdr's `HERDR_ENV` and socket): start `claude` there, not `ddev claude`, which runs
  in the web container where Herdr cannot be reached.

## Contribute to Drupal AI

Drupal 11 with the standard profile, and these questions:

| Question | Default |
|---|---|
| AI module branch to check out | `1.x` |
| AI ecosystem modules to check out with git | `ai_agents` (choose any of 25: providers, ai_agents, ai_image_alt_text, ai_translate, ai_ckeditor, ai_validations, ai_integration_eca, the vector database providers, tool, mcp_server, canvas, ...) |
| Default AI provider | `openai` |
| OpenAI, Anthropic and Gemini API keys, Ollama URL | empty (skipped) |

- **Git checkouts:** the AI module, and each chosen ecosystem module, from git
  (`preferred-install: source`), so you can add an issue fork as a remote and work on a
  branch. An ecosystem module goes on its project's default branch; when that does not fit
  the AI version, Composer takes the newest version that does. `.dev-setup/checkouts.txt`
  lists what you got.
- **CI's dependencies:** the `require-dev` packages of AI and of each chosen module (such
  as `token`, `tool`, `search_api` and `webform`), as drupal.org CI installs them, so tests
  and phpstan behave the same locally.
- **Providers:** for each key you give, the provider module plus a Key entity that reads
  the key from `.ddev/.env`, so it is never stored in the database. The default provider's
  own default models become the site defaults. EchoAI (`ai_test`), a test provider that
  answers with its input, is always enabled.
  To change a key later: edit `.ddev/.env`, run `ddev restart`, then
  `ddev exec bash .dev-setup/contrib-ai-providers.sh`.
- **Enabled:** `ai`, `ai_api_explorer`, `key`, `dblog`, `ai_test`, the chosen ecosystem
  modules (when they can be enabled), and test module discovery in `settings.php`.

## Build a Drupal website

Drupal CMS, plus:

- **Module knowledge MCP server** ([ddev-drupal-agent-module-knowledge-mcp](https://github.com/Drupal-AI/ddev-drupal-agent-module-knowledge-mcp)):
  a DDEV service that answers questions about some 10,000 contrib modules. It is set up
  for Claude Code (`.mcp.json`), OpenCode and Codex at
  `http://<name>.ddev.site:9130/mcp`, an address that works from the host and from the
  web container.
- **Design and theming skills:**
  - **drupal-theme** and **drupal-theme-spec** from
    [ivanboring/magoocomponentui](https://github.com/ivanboring/magoocomponentui): build a
    Drupal theme from the Magoo component catalog, from a design reference or a description;
  - **create-design-md** from [ibelick/skills](https://www.ui-skills.com/skills/ibelick/create-design-md):
    writes a `DESIGN.md` from a codebase or a live site.

## How it works

The installer reads the JSON configs in `.drupalaibp/` and runs the scripts in
`.drupalaibp/.dev-setup/` at points in its build ([config reference](https://project.pages.drupalcode.org/one_line_installer/drupalaibp-json/)):

| Script | When | Where | Setup |
|---|---|---|---|
| `dev-tooling.sh` | `before_ddev_start` | host | both: writes the Dockerfile and DDEV config for the browser and video tools |
| `contrib-ai-checkout.sh` | `before_provision_from_config` | web | contrib: the AI and ecosystem checkouts, test module discovery |
| `contrib-ai-modules.sh` | `provision_from_config_done` | web | contrib: enables the ecosystem modules |
| `contrib-ai-providers.sh` | `provision_from_config_done` | web | contrib: providers, keys and defaults |
| `knowledge-mcp.sh` | `restart_ddev_done` | web | site: points the agents at the MCP server |
| `herdr-skill.sh` | `install_skills_done` | web | both: adds the Herdr skill when you use Herdr |

The scripts end up in the project's `.dev-setup/` folder, so you can run them again.

## Try a change locally

Point the installer at a checkout of this repository instead of GitHub:

```bash
bash <(curl -fsSL https://aibp.drupalstarforge.ai/install.sh) /path/to/drupal-dev-setups --config contrib-ai
```

The skills still come from GitHub (`ivanboring/drupal-dev-setups`). To try changed
skills, copy them into a project's `.agents/skills/`.
