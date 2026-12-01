#!/usr/bin/env bash
# Print grype vulnerability counts by severity for one image reference.
# Usage: scan.sh <grype-source> [platform]   e.g. docker:local/foo:1.0  registry:keyfactor/foo:1.0
set -euo pipefail

src="${1:?usage: scan.sh <grype-source> [platform]}"
platform="${2:-}"

grype -q ${platform:+--platform "$platform"} -o json "$src" \
  | jq -r --arg src "$src" '
      [.matches[].vulnerability.severity] as $s
      | ["Critical","High","Medium","Low","Negligible","Unknown"]
      | map(. as $k | ($s | map(select(. == $k)) | length))
      | "\($src)\tC=\(.[0]) H=\(.[1]) M=\(.[2]) L=\(.[3]) N=\(.[4]) U=\(.[5]) total=\(add)"'
