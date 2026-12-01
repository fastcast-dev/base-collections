#!/usr/bin/env bash
# Run a command in the tools container (tools/Dockerfile), so the host needs only Docker, plus
# chainctl for --auth. Usage: tools.sh [--auth] [--kube] [--host-net] <command> [args ...]
#
#   --auth      mint a short-lived cgr.dev token on the host (chainctl auth token) and pass it on
#               stdin. The container writes it to an in-memory (tmpfs) Docker config, so it never
#               lands on disk, in an env var or in a build arg. The command can't read stdin.
#   --kube      give the container a kubeconfig holding only $KUBE_CONTEXT (default orbstack),
#               written to dist/tmp with mode 600 and removed afterwards. Contexts containing
#               "prod" are refused. Skipped when SKIP_CLUSTER=1.
#   --host-net  host networking, for tests that reach published ports and port-forwards on localhost.
#
# The repo is mounted at its own path and TMPDIR is dist/tmp, so paths given to `docker run -v` from
# inside the container mean the same thing to the Docker daemon. Caches (grype DB, Sigstore TUF,
# helm) live in .tools-cache/.
#
# TOOLS_LOCAL=1 runs the command directly on the host instead, using your own tools.
# TOOLS_BASE overrides the tools image's base (e.g. wolfi-base through a registry mirror).
set -euo pipefail

auth=0 kube=0 hostnet=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --auth) auth=1 ;;
    --kube) kube=1 ;;
    --host-net) hostnet=1 ;;
    --) shift; break ;;
    *) break ;;
  esac
  shift
done
[[ $# -gt 0 ]] || { echo "usage: tools.sh [--auth] [--kube] [--host-net] <command> [args ...]" >&2; exit 2; }

# Already inside the tools container, or bringing your own tools: just run it.
if [[ -n "${IN_TOOLS_CONTAINER:-}" || "${TOOLS_LOCAL:-0}" == 1 ]]; then exec "$@"; fi

root=$(cd "$(dirname "$0")/.." && pwd -P)
here=$(pwd -P)
case "$here/" in "$root"/*) ;; *) echo "tools.sh: run from inside $root" >&2; exit 1 ;; esac

tag="local/image-rebuild-tools:$({ cat "$root/tools/Dockerfile" "$root/tools/entrypoint.sh"; echo "${TOOLS_BASE:-}"; } | cksum | cut -d' ' -f1)"
if ! docker image inspect "$tag" >/dev/null 2>&1; then
  echo "tools: building $tag (first run only)" >&2
  docker buildx build --load -q ${TOOLS_BASE:+--build-arg TOOLS_BASE="$TOOLS_BASE"} -t "$tag" "$root/tools" >/dev/null
fi

mkdir -p "$root/dist/tmp" "$root/.tools-cache"
args=(run --rm -i --init
  -v "$root:$root" -w "$here"
  -v /var/run/docker.sock:/var/run/docker.sock
  --tmpfs /home/tools:mode=1777
  -e TMPDIR="$root/dist/tmp"
  -e XDG_CACHE_HOME="$root/.tools-cache"
  -e TUF_ROOT="$root/.tools-cache/sigstore")

# Named, non-secret settings only; each is passed only when set on the host.
for v in CG_ORG CG_REGISTRY ARCH IMAGE_SYNCER CUSTOM_IMAGE_BUILDER \
         KUBE_CONTEXT SKIP_CLUSTER KEEP LOCAL_REF LOCK_DIR BROKER_IMAGE INIT_IMAGE TEST_NAMESPACE \
         PG_TEST_IMAGE SKIP_PARITY COMPARE_UPSTREAM GRYPE_DB_UPDATE_URL GITHUB_MIRROR; do
  [[ -n "${!v+x}" ]] && args+=(-e "$v")
done

# Linux hosts: run as the calling user so files in dist/ aren't root-owned. (On macOS, Docker
# Desktop and OrbStack map bind-mount ownership to the user already.)
if [[ "$(uname -s)" == Linux ]]; then
  args+=(--user "$(id -u):$(id -g)" --group-add "$(stat -c %g /var/run/docker.sock)")
fi
[[ $hostnet == 1 ]] && args+=(--network host)
[[ $auth == 0 && -t 0 && -t 1 ]] && args+=(-t)

kubeconfig=""
cleanup() { [[ -n "$kubeconfig" ]] && rm -f "$kubeconfig"; return 0; }
trap cleanup EXIT

if [[ $kube == 1 && "${SKIP_CLUSTER:-0}" != 1 ]]; then
  ctx="${KUBE_CONTEXT:-orbstack}"
  case "$ctx" in *prod*) echo "tools.sh: refusing kube context '$ctx'" >&2; exit 1 ;; esac
  # Look for the context in $KUBECONFIG (or ~/.kube/config), then OrbStack's own kubeconfig.
  IFS=: read -ra sources <<<"${KUBECONFIG:-$HOME/.kube/config}"
  sources+=("$HOME/.orbstack/k8s/config.yml")
  kubeconfig="$root/dist/tmp/kubeconfig.$$"
  ( umask 077; : > "$kubeconfig" )
  found=0
  for src in "${sources[@]}"; do
    [[ -f "$src" ]] || continue
    if docker run --rm -i --entrypoint kubectl "$tag" config view --minify --flatten \
         --context "$ctx" --kubeconfig /dev/stdin <"$src" >"$kubeconfig" 2>/dev/null; then
      found=1; break
    fi
  done
  [[ $found == 1 ]] || { echo "tools.sh: kube context '$ctx' not found in ${sources[*]}" >&2; exit 1; }
  args+=(-e KUBECONFIG="$kubeconfig")
fi

set +e
if [[ $auth == 1 ]]; then
  args+=(-e TOOLS_TOKEN_STDIN=1)
  chainctl auth token --audience cgr.dev | docker "${args[@]}" "$tag" "$@"
else
  docker "${args[@]}" "$tag" "$@"
fi
rc=$?
exit $rc
