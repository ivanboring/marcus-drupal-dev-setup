#!/usr/bin/env bash
# Puts a browser, a virtual display, chromedriver and ffmpeg into the DDEV web
# container, for agent-browser, the video testing skills and FunctionalJavascript
# tests. Runs on the host before DDEV first starts, so the first start builds
# the web image with them and no extra restart is needed.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -euo pipefail

mkdir -p .ddev/web-build

cat > .ddev/web-build/Dockerfile.dev-tooling <<'DOCKER'
# Added by drupal-dev-setups: Chromium, chromedriver, Xvfb and ffmpeg for
# agent-browser, before/after test videos and FunctionalJavascript tests.
RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    chromium chromium-driver ffmpeg xvfb x11-utils xauth \
    fonts-dejavu-core fonts-liberation fonts-noto-cjk \
  && rm -rf /var/lib/apt/lists/*
# agent-browser drives the system Chromium (see AGENT_BROWSER_EXECUTABLE_PATH).
RUN npm install -g agent-browser
DOCKER

cat > .ddev/config.dev-tooling.yaml <<'YAML'
# Added by drupal-dev-setups. Chromium's sandbox does not work in the
# container, so it runs with --no-sandbox. Chromium in the container does not
# trust DDEV's local certificate, so it ignores certificate errors.
web_environment:
  - AGENT_BROWSER_EXECUTABLE_PATH=/usr/bin/chromium
  - AGENT_BROWSER_ARGS=--no-sandbox,--disable-dev-shm-usage,--ignore-certificate-errors
  - CHROMEDRIVER_PATH=/usr/bin/chromedriver
YAML

# The Claude add-on copies ~/.claude into the container on every start, but
# not ~/.claude.json, so Claude Code would show its first-run screens on every
# start (and an orchestrator's prompt would land in them). Mark the first run
# as done, take the theme from the host's backup, and trust the project folder.
cat > .ddev/config.agent-start.yaml <<'YAML'
# Added by marcus-drupal-dev-setup: Claude Code starts without first-run screens.
hooks:
  post-start:
    - exec: |
        f="$HOME/.claude.json"
        [ -s "$f" ] || echo '{}' > "$f"
        theme="$(ls -t "$HOME"/.claude/backups/.claude.json.backup.* 2>/dev/null | head -1 | xargs -r jq -r '.theme // empty' 2>/dev/null)"
        jq --arg theme "${theme:-dark}" '.hasCompletedOnboarding = true | .theme = (.theme // $theme)
          | .projects["/var/www/html"].hasTrustDialogAccepted = true' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
        chmod 600 "$f"
YAML

echo "dev-tooling: the web image gets Chromium, chromedriver, Xvfb, ffmpeg and agent-browser."
