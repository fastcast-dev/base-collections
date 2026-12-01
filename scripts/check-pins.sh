#!/usr/bin/env bash
# Check that every Chainguard (${CG_REGISTRY}/${CG_ORG}) FROM line in images/<name>/Dockerfile is pinned by digest
# and matches a BASE_* entry in versions.env, and the reverse.
set -euo pipefail

dir="images/${1:?usage: check-pins.sh <image>}"
fail=0

from_pins=$(grep -E '^FROM ' "$dir/Dockerfile" | grep -oE '\$\{CG_REGISTRY\}/\$\{CG_ORG\}/[^ ]+' | sed 's#${CG_REGISTRY}/${CG_ORG}/##' | sort -u)
if grep -nE '^FROM .*cgr\.dev/' "$dir/Dockerfile"; then echo "FROM hard-codes cgr.dev; use \${CG_REGISTRY}"; fail=1; fi
env_pins=$(grep -E '^BASE_[A-Z0-9_]+=' "$dir/versions.env" | cut -d= -f2- | sed -E 's#^([^:@]+)(:[^@]+)?@#\1@#' | sort -u)

for p in $from_pins; do
  [[ "$p" == *@sha256:* ]] || { echo "unpinned base in Dockerfile: $p"; fail=1; continue; }
  grep -qxF "$p" <<<"$env_pins" || { echo "Dockerfile base not in versions.env: $p"; fail=1; }
done
for p in $env_pins; do
  grep -qxF "$p" <<<"$from_pins" || { echo "versions.env base not in Dockerfile: $p"; fail=1; }
done

if grep -nE '^FROM .*:latest' "$dir/Dockerfile"; then echo "FROM uses :latest"; fail=1; fi
[[ $fail -eq 0 ]] && echo "pins OK: $(echo $from_pins | wc -w | tr -d ' ') base(s)"
exit $fail
