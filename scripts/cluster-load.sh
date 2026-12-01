#!/usr/bin/env bash
# Prepare images for a test cluster. Usage: cluster-load.sh <kube-context> [image ...]
#
# Refuses contexts whose name contains "prod". On kind (context kind-<name>), images present in the
# local Docker store are loaded into the cluster, because kind nodes don't share Docker's store
# (OrbStack does, so there's nothing to do there). Images not present locally are left for the
# node to pull.
set -euo pipefail

ctx="${1:?usage: cluster-load.sh <kube-context> [image ...]}"; shift
case "$ctx" in
  *prod*) echo "refusing to run tests against kube context '$ctx'" >&2; exit 1 ;;
esac

[[ "$ctx" == kind-* ]] || exit 0
for img in "$@"; do
  [[ -n "$img" ]] || continue
  if docker image inspect "$img" >/dev/null 2>&1; then
    kind load docker-image "$img" --name "${ctx#kind-}" >/dev/null
    echo "  loaded $img into kind cluster ${ctx#kind-}"
  fi
done
