#!/usr/bin/env bash
# Entrypoint of the tools image. With TOOLS_TOKEN_STDIN=1 (scripts/tools.sh --auth), the first line
# of stdin is a short-lived cgr.dev token, written to a Docker config in $HOME, which
# scripts/tools.sh mounts as tmpfs. docker, crane, cosign, grype, syft and helm all read it from there.
set -euo pipefail

mkdir -p "$DOCKER_CONFIG"
if [[ "${TOOLS_TOKEN_STDIN:-0}" == 1 ]]; then
  IFS= read -r token || true
  [[ -n "${token:-}" ]] || { echo "tools: no cgr.dev token on stdin (is chainctl logged in? chainctl auth login)" >&2; exit 1; }
  umask 077
  printf '{"auths":{"cgr.dev":{"auth":"%s"}}}\n' "$(printf '_token:%s' "$token" | base64 -w0)" > "$DOCKER_CONFIG/config.json"
  unset token
fi
exec "$@"
