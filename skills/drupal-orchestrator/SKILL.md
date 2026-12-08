---
name: drupal-orchestrator
description: Use when coordinating coding agents across DDEV sites or Coder workspaces - list the sites and their agents, start an agent in a site with Herdr, send it a task (such as reviewing, testing or working on a drupal.org issue, or drafting a new one), check its output or status, create a drupal.org issue from a draft, and stop sites. Runs on the host inside a Herdr pane.
---

# Orchestrating agents in DDEV sites

You run on the **host**, in a Herdr pane. The sites' agents run in their own Herdr
workspaces, each as `ddev claude` inside its DDEV web container (or in a Coder workspace).
You start them, give them tasks, read their output and wait for them.

**Your only tool is `orc`.** This folder's Claude Code settings use the `dontAsk`
permission mode and allow one command: `orc`, run by its path. Any other command, and
any file read or edit outside this folder, is refused, by design. You never read or change
code: the site agents do that in their sites. Always call it exactly like this (a
variable such as `$O` does not match the allowed command):

```bash
.agents/skills/drupal-orchestrator/orc sites     # DDEV sites, their setup and agents
.agents/skills/drupal-orchestrator/orc agents    # the agents orc started, and their status
```

Below, `orc` stands for `.agents/skills/drupal-orchestrator/orc`.

| Command | Does |
|---|---|
| `orc start <site> [--prompt TEXT]` | Starts the site if needed, opens a Herdr workspace in its folder, starts `ddev claude` there and names the agent after the site. |
| `orc prompt <agent> "<text>" [--wait]` | Sends a task. With `--wait`, returns when the agent is idle, done or blocked. |
| `orc read <agent> [--lines N]` | Shows the agent's recent output. |
| `orc wait <agent> [--until done,blocked] [--timeout S]` | Waits for a status change. |
| `orc issue <site> review <issue> <mr>` / `work <issue>` / `test <issue>` | Gives a contrib-ai site's agent an existing drupal.org issue (its drupal-issue skill). |
| `orc draft <site> [--project P] <what>` | Asks a contrib-ai site's agent to draft a new issue: it checks for duplicates, reproduces, finds the cause and writes `issue.md`. |
| `orc drafts <site>` | The site's drafts, and the issue URL of each one already posted. |
| `orc show-draft <site> <draft>` | Prints a draft. |
| `orc create-issue <site> <draft> [--dry-run]` | Posts the draft as a new issue on git.drupalcode.org, with its screenshots. |
| `orc stop <site>` | `ddev stop`, when none of its agents is working. |
| `orc sites --coder`, `orc start <site> --coder <workspace> --dir <folder>` | The same for DDEV sites in Coder workspaces. |

orc only reads, prompts and waits for agents it started. Agents the user started
themselves are their own work and orc refuses them.

## How to work

1. `orc sites` first. Use the sites that exist; create no new ones unless the user asks
   (a new site comes from the One Line Installer, which asks questions on the host).
2. One task per agent at a time. Give each a clear, complete task: what to do, where to
   write results, and to end with a one-line summary. Contrib-ai sites have the
   **drupal-issue** skill: `orc issue` and `orc draft` write that prompt for you.
3. Wait with `orc wait` instead of polling. Then `orc read` and report to the user: the
   agent's summary line, the files it wrote (paths in that site), and anything it asks.
4. **Blocked** means the agent waits for an answer or a permission. Read it and tell the
   user. Never answer a permission prompt for an agent, and never send it secrets.
5. The machine may have little memory: before starting more sites, check what runs
   (`orc sites`) and suggest `orc stop` for sites that are done.

## Creating an issue

1. `orc draft <site> <what>`, then `orc wait <site>` and `orc read <site>`. The summary line
   says `ready`, `duplicate of <issue>` or `cannot reproduce`. Only `ready` gets posted.
2. `orc show-draft <site> <draft>`. Check it: a clear title, steps a person can follow,
   the cause, a proposed resolution, the AI disclosure, no secrets, simple technical
   English. For changes, ask the agent (`orc prompt <site> "In issue.md, ..."`), then
   read it again.
3. Post only when the user asked you to create this issue. Run
   `orc create-issue <site> <draft> --dry-run` first, then without `--dry-run`. Report the
   URL. orc refuses a draft that was posted already, and creates at most 5 issues a day.

## Rules

- Agents in the sites never push or post on drupal.org. You post only new issues, with
  `orc create-issue`, when the user asked for them. No comments, no other changes.
- Never put secrets, personal data or anything from private or security issues in a draft.
- `ddev claude` sees only its own site. To compare or combine work across sites, ask each
  site's agent for its results and combine them in your answer.
- An agent's status comes from Herdr reading its screen (`HERDR_AGENT=claude` tells Herdr
  that `ddev claude` is Claude). If a status looks wrong, `orc read` it.

## Coder workspaces

`orc sites --coder` lists your Coder workspaces and the DDEV sites in the running ones
(`coder ssh <workspace> -- ddev list`). `orc start <name> --coder <workspace> --dir <folder>`
starts the workspace if needed and runs `ddev claude` in that folder over `coder ssh`, in
a Herdr workspace on this machine, so `orc read/prompt/wait` work the same. Drafts and
`orc create-issue` work for local sites only. It needs the `coder` CLI, logged in
(`coder login <url>`).
