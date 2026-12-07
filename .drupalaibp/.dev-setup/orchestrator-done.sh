#!/usr/bin/env bash
# The orchestrator runs on the host; this folder's own DDEV project was only
# needed to install the skills. Stop it to free memory.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
ddev stop >/dev/null 2>&1 && echo "orchestrator: stopped this folder's DDEV project (not needed to run the orchestrator)."
exit 0
