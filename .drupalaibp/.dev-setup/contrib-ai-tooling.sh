#!/usr/bin/env bash
# Runs on the host before DDEV first starts:
#
# - glab (the GitLab CLI) in the web image.
# - The fork-only GitLab proxy, a small nginx service (gitlab-proxy). git and
#   glab in the web container reach git.drupalcode.org through it. It holds
#   the GitLab token: reads pass everywhere, writes only reach the repository
#   and merge requests of issue forks (issue/<project>-<nr>).
# - The token moves out of .ddev/.env (which the agent can read) to
#   ~/.config/marcus-drupal-dev-setup/<project>/gitlab-token, which only the
#   proxy container mounts.
# - .ddev/ is read-only inside the web container, so the agent cannot change
#   the proxy or mount the token (or anything else) for the next start.
# - No DDEV SSH agent in this project, so your SSH keys never reach the agent.
#
# To change the token later: write it to that file, then `ddev restart`.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -euo pipefail

name="$(sed -n 's/^name:[[:space:]]*//p' .ddev/config.yaml | tr -d "\"'" | head -1)"
[[ -n "$name" ]] || name="$(basename "$PWD" | tr '[:upper:]' '[:lower:]')"

# The token: out of .ddev/.env, into a file only the proxy sees.
token_dir="$HOME/.config/marcus-drupal-dev-setup/$name"
mkdir -p "$token_dir"
chmod 700 "$HOME/.config/marcus-drupal-dev-setup" "$token_dir"
token="${GITLAB_TOKEN:-}"
if [[ -z "$token" && -f .ddev/.env ]]; then
  token="$(sed -n 's/^GITLAB_TOKEN=//p' .ddev/.env | tail -1 | tr -d "\"' ")"
fi
touch "$token_dir/gitlab-token"
chmod 600 "$token_dir/gitlab-token"
if [[ -n "$token" ]]; then
  printf '%s\n' "$token" > "$token_dir/gitlab-token"
  echo "contrib-ai: GitLab token stored in $token_dir/gitlab-token (fork-only writes through gitlab-proxy)."
else
  echo "contrib-ai: no GitLab token; git and glab read anonymously. To add one later: put it in $token_dir/gitlab-token, then ddev restart."
fi
if [[ -f .ddev/.env ]]; then
  sed -i 's/^GITLAB_TOKEN=.*/GITLAB_TOKEN=/' .ddev/.env
fi

mkdir -p .ddev/web-build .ddev/gitlab-proxy

# The proxy: nginx with an njs policy, and a start script that reads the token.
cat > .ddev/gitlab-proxy/nginx.conf <<'NGINX_CONF'
# Fork-only GitLab proxy for git.drupalcode.org.
#
# The web container (and the coding agent in it) reaches git.drupalcode.org
# through this proxy. The proxy adds the GitLab token, which only this
# container can read. Reads pass everywhere; writes (API calls other than
# GET/HEAD, git push, GraphQL mutations) only reach the repository and merge
# requests of issue forks (issue/<project>-<nr>). See policy.js.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
load_module modules/ngx_http_js_module.so;

worker_processes 1;
error_log /dev/stderr warn;
pid /tmp/nginx.pid;

events { worker_connections 256; }

http {
  access_log /dev/stdout;
  resolver 127.0.0.11 ipv6=off valid=300s;
  js_import policy from /etc/nginx/gitlab-proxy/policy.js;

  # $gitlab_bearer and $gitlab_basic: written at start from /run/gitlab-token.
  include /tmp/gitlab-token.conf;

  client_max_body_size 0;
  proxy_request_buffering off;
  proxy_buffering off;
  proxy_read_timeout 600s;
  proxy_ssl_server_name on;
  proxy_ssl_name git.drupalcode.org;
  proxy_http_version 1.1;

  server {
    listen 80;

    # Upstream headers are set here only: a location with its own
    # proxy_set_header would drop all of them. The client's own credentials
    # and cookies never pass; each location picks the proxy's token ($auth).
    set $upstream https://git.drupalcode.org;
    set $auth "";
    proxy_set_header Host git.drupalcode.org;
    proxy_set_header Authorization $auth;
    proxy_set_header PRIVATE-TOKEN "";
    proxy_set_header JOB-TOKEN "";
    proxy_set_header Cookie "";
    proxy_set_header Connection "";

    # git fetch and push on issue forks.
    location ~ ^/issue/[A-Za-z0-9_.-]+\.git/(info/refs|git-upload-pack|git-receive-pack)$ {
      set $auth $gitlab_basic;
      proxy_pass $upstream$request_uri;
    }
    # git push anywhere else: blocked.
    location ~ /git-receive-pack$ {
      return 403 "Blocked by the fork-only GitLab proxy: git push only works to issue forks (https://git.drupalcode.org/issue/<project>-<issue>.git).\n";
    }
    # git fetch and clone: everywhere. The first step of a push (info/refs for
    # git-receive-pack) is blocked here too, so git shows the reason.
    location ~ \.git/(info/refs|git-upload-pack)$ {
      if ($arg_service = "git-receive-pack") {
        return 403 "Blocked by the fork-only GitLab proxy: git push only works to issue forks (https://git.drupalcode.org/issue/<project>-<issue>.git).\n";
      }
      limit_except GET HEAD POST { deny all; }
      set $auth $gitlab_basic;
      proxy_pass $upstream$request_uri;
    }

    # API (REST and GraphQL): policy.js decides, then @api forwards.
    location /api/ {
      client_body_buffer_size 4m;
      client_max_body_size 4m;
      proxy_request_buffering on;
      js_content policy.api;
    }
    location @api {
      set $auth $gitlab_bearer;
      proxy_pass $upstream$request_uri;
    }

    # Anything else (web pages, raw files): read only, anonymous.
    location / {
      limit_except GET HEAD { deny all; }
      proxy_pass $upstream$request_uri;
    }
  }
}
NGINX_CONF

cat > .ddev/gitlab-proxy/policy.js <<'POLICY_JS'
// Decides which GitLab API requests the fork-only proxy forwards.
// Part of https://github.com/ivanboring/marcus-drupal-dev-setup

// Writes in a fork: its repository (branches, commits, files) and its own
// merge requests. Not the fork itself (delete, settings, members): drupal.org
// issue forks are shared by everyone working on the issue.
const FORK = /^\/api\/v4\/projects\/issue%2F[A-Za-z0-9_.-]+\/(repository|merge_requests)(\/|\?|$)/i;

function deny(r, why) {
  r.headersOut['Content-Type'] = 'application/json';
  r.return(403, JSON.stringify({
    message: 'Blocked by the fork-only GitLab proxy: ' + why,
  }) + '\n');
}

// GraphQL: queries pass, mutations do not.
function hasMutation(body) {
  let data;
  try {
    data = JSON.parse(body || '{}');
  } catch (e) {
    return true;
  }
  const ops = Array.isArray(data) ? data : [data];
  return ops.some((op) => !op || typeof op.query !== 'string' || /(^|\})\s*mutation\b/.test(op.query.replace(/#[^\n]*/g, '').trim()));
}

function api(r) {
  const path = r.variables.request_uri;
  const method = r.method;

  if (method === 'GET' || method === 'HEAD') {
    return r.internalRedirect('@api');
  }
  if (path.split('?')[0] === '/api/graphql') {
    if (method === 'POST' && !hasMutation(r.requestText)) {
      return r.internalRedirect('@api');
    }
    return deny(r, 'GraphQL mutations are not allowed.');
  }
  if (FORK.test(path)) {
    // A merge request created in a fork targets another project; that is a
    // write outside the fork.
    const body = r.requestText || '';
    if (/target_project_id/.test(body) || /[?&]target_project_id=/.test(path)) {
      return deny(r, 'creating merge requests into other projects is not allowed (create the MR on drupal.org yourself).');
    }
    return r.internalRedirect('@api');
  }
  return deny(r, method + ' is only allowed on an issue fork\'s repository and merge requests (/api/v4/projects/issue%2F<project>-<issue>/repository/...).');
}

export default { api };
POLICY_JS

cat > .ddev/gitlab-proxy/40-gitlab-token.sh <<'TOKEN_SH'
#!/bin/sh
# Turns /run/gitlab-token (mounted from the host, outside the project) into
# the headers nginx adds. No token: requests go to GitLab anonymously.
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -eu
token=""
[ -f /run/gitlab-token ] && token="$(tr -d ' \r\n' < /run/gitlab-token)"
if [ -n "$token" ]; then
  basic="$(printf 'oauth2:%s' "$token" | base64 | tr -d '\n')"
  printf 'map $host $gitlab_bearer { default "Bearer %s"; }\nmap $host $gitlab_basic { default "Basic %s"; }\n' "$token" "$basic" > /tmp/gitlab-token.conf
  echo "gitlab-proxy: using the GitLab token (fork-only writes)"
else
  printf 'map $host $gitlab_bearer { default ""; }\nmap $host $gitlab_basic { default ""; }\n' > /tmp/gitlab-token.conf
  echo "gitlab-proxy: no GitLab token, read-only anonymous access"
fi
chmod 600 /tmp/gitlab-token.conf
TOKEN_SH
chmod +x .ddev/gitlab-proxy/40-gitlab-token.sh

cat > .ddev/web-build/Dockerfile.glab <<'DOCKER'
# Added by marcus-drupal-dev-setup: glab, the GitLab CLI, for drupal.org issues
# and merge requests (git.drupalcode.org, through gitlab-proxy).
RUN set -eux; \
  version="$(curl -fsSL https://gitlab.com/api/v4/projects/gitlab-org%2Fcli/releases/permalink/latest | jq -r .tag_name)"; \
  arch="$(dpkg --print-architecture)"; \
  curl -fsSL -o /tmp/glab.deb "https://gitlab.com/gitlab-org/cli/-/releases/${version}/downloads/glab_${version#v}_linux_${arch}.deb"; \
  dpkg -i /tmp/glab.deb; \
  rm -f /tmp/glab.deb
DOCKER

cat > .ddev/docker-compose.gitlab-proxy.yaml <<'YAML'
# Added by marcus-drupal-dev-setup: the fork-only GitLab proxy, and .ddev/
# read-only in the web container. See .dev-setup/contrib-ai-tooling.sh.
services:
  gitlab-proxy:
    container_name: ddev-${DDEV_SITENAME}-gitlab-proxy
    image: nginx:alpine
    command: ["nginx", "-c", "/etc/nginx/gitlab-proxy/nginx.conf", "-g", "daemon off;"]
    restart: "no"
    labels:
      com.ddev.site-name: ${DDEV_SITENAME}
      com.ddev.approot: ${DDEV_APPROOT}
    volumes:
      - ./gitlab-proxy:/etc/nginx/gitlab-proxy:ro
      - ./gitlab-proxy/40-gitlab-token.sh:/docker-entrypoint.d/40-gitlab-token.sh:ro
      - ${HOME}/.config/marcus-drupal-dev-setup/${DDEV_SITENAME}/gitlab-token:/run/gitlab-token:ro
  web:
    volumes:
      - .:/var/www/html/.ddev:ro
YAML

cat > .ddev/config.contrib-ai.yaml <<'YAML'
# Added by marcus-drupal-dev-setup: git and glab reach git.drupalcode.org through
# the fork-only proxy (gitlab-proxy), and the DDEV SSH agent stays out.
omit_containers: [ddev-ssh-agent]
web_environment:
  - "GITLAB_HOST=gitlab-proxy"
  - "API_PROTOCOL=http"
  - "GLAB_SEND_TELEMETRY=false"
  - "GIT_CONFIG_COUNT=3"
  - "GIT_CONFIG_KEY_0=url.http://gitlab-proxy/.insteadOf"
  - "GIT_CONFIG_VALUE_0=https://git.drupalcode.org/"
  - "GIT_CONFIG_KEY_1=url.http://gitlab-proxy/.insteadOf"
  - "GIT_CONFIG_VALUE_1=git@git.drupal.org:"
  - "GIT_CONFIG_KEY_2=url.http://gitlab-proxy/.insteadOf"
  - "GIT_CONFIG_VALUE_2=ssh://git@git.drupal.org/"
YAML

echo "contrib-ai: the web image gets glab; git and glab go through the fork-only GitLab proxy."
