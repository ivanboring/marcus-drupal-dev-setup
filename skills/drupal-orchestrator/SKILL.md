---
name: drupal-orchestrator
description: Use when coordinating coding agents across DDEV sites or Coder workspaces - list the sites and their agents, start an agent in a site with Herdr, send it a task (such as reviewing, testing or working on a drupal.org issue), check its output or status, and stop sites. Runs on the host inside a Herdr pane.
---

# Orchestrating agents in DDEV sites

You run on the **host**, in a Herdr pane. The sites' agents run in their own Herdr
workspaces, each as `ddev claude` inside its DDEV web container (or in a Coder workspace).
You start them, give them tasks, read their output and wait for them. All commands go
through `orc` next to this file:

```bash
O=.agents/skills/drupal-orchestrator/orc   # or .claude/skills/...
$O sites                 # DDEV sites, the setup each was built with, and their agents
$O agents                # agents in this Herdr session and their status
```

| Command | Does |
|---|---|
| `$O start <site> [--prompt TEXT]` | Starts the site if needed, opens a Herdr workspace in its folder, starts `ddev claude` there and names the agent after the site. |
| `$O prompt <agent> "<text>" [--wait]` | Sends a task. With `--wait`, returns when the agent is idle, done or blocked. |
| `$O read <agent> [--lines N]` | Shows the agent's recent output. |
| `$O wait <agent> [--until done,blocked] [--timeout S]` | Waits for a status change. |
| `$O issue <site> review <issue> <mr>` / `work <issue>` / `test <issue>` | Gives a contrib-ai site's agent a drupal.org issue (its drupal-issue skill). |
| `$O stop <site>` | `ddev stop`, when none of its agents is working. |
| `$O sites --coder`, `$O start <site> --coder <workspace> --dir <folder>` | The same for DDEV sites in Coder workspaces. |

For anything else (splitting panes, other agent kinds, notifications) use the **herdr**
skill and `herdr --help`.

## How to work

1. `$O sites` first. Use the sites that exist; create no new ones unless the user asks
   (a new site comes from the One Line Installer, which asks questions on the host).
2. One task per agent at a time. Give each a clear, complete task: what to do, where to
   write results, and to end with a one-line summary. Contrib-ai sites have the
   **drupal-issue** skill: `$O issue` writes that prompt for you.
3. Wait with `$O wait` instead of polling. Then `$O read` and report to the user: the
   agent's summary line, the files it wrote (paths in that site), and anything it asks.
4. **Blocked** means the agent waits for an answer or a permission. Read it and tell the
   user. Never answer a permission prompt for an agent, and never send it secrets.
5. The machine may have little memory: before starting more sites, check what runs
   (`$O sites`) and suggest `$O stop` for sites that are done.

## Rules

- Agents in the sites never push or post on drupal.org; neither do you. The user does.
- Only send prompts to agents you started or the user named. Other agents in the Herdr
  session belong to the user's own work: read them only when asked.
- `ddev claude` sees only its own site. To compare or combine work across sites, read the
  files from the host (each site's folder is shown by `$O sites`).
- An agent's status comes from Herdr reading its screen (`HERDR_AGENT=claude` tells Herdr
  that `ddev claude` is Claude). If a status looks wrong, `$O read` it.

## Coder workspaces

`$O sites --coder` lists your Coder workspaces and the DDEV sites in the running ones
(`coder ssh <workspace> -- ddev list`). `$O start <name> --coder <workspace> --dir <folder>`
starts the workspace if needed and runs `ddev claude` in that folder over `coder ssh`, in
a Herdr workspace on this machine, so `$O read/prompt/wait` work the same. It needs the
`coder` CLI, logged in (`coder login <url>`).
