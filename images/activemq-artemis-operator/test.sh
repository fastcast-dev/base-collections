#!/usr/bin/env bash
# Smoke and functional tests for local/activemq-artemis-operator.
#
#   1. image checks: user, entrypoint, labels, upstream path layout, no shell or package manager,
#      --help, build info, dynamic linking
#   2. cluster: the upstream operator chart from the same commit (image overridden), CRDs,
#      /healthz and /readyz, and an ActiveMQArtemis CR reconciled to a Ready broker
#
# Broker images default to upstream's 2.57.0 images. Override them to test our own:
#   BROKER_IMAGE=local/activemq-artemis-broker-kubernetes:X INIT_IMAGE=local/activemq-artemis-broker-init:X
# The cluster step only ever uses the OrbStack context and takes the "artemis" lock.
# Set KEEP=1 to leave everything installed (the lock is still released).
set -euo pipefail

: "${CG_ORG:?set CG_ORG}"
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=versions.env
: "${CG_REGISTRY:=cgr.dev}"
source "$here/versions.env"
REF="${LOCAL_REF:-local/activemq-artemis-operator:${UPSTREAM_VERSION}}"
BROKER_IMAGE="${BROKER_IMAGE:-$TEST_BROKER_IMAGE}"
INIT_IMAGE="${INIT_IMAGE:-$TEST_INIT_IMAGE}"
# Kube context: defaults to orbstack; override with KUBE_CONTEXT (e.g. kind-image-rebuilds).
CTX="${KUBE_CONTEXT:-orbstack}"
NS="${TEST_NAMESPACE:-artemis-operator-test}"
PORT=18201
LOCK_DIR="${LOCK_DIR:-${TMPDIR:-/tmp}/image-rebuild-locks}"
BIN=/home/activemq-artemis-operator/bin
k() { kubectl --context "$CTX" "$@"; }
h() { helm --kube-context "$CTX" "$@"; }

pass() { printf '  \033[32mPASS\033[0m %s\n' "$*"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$*"; exit 1; }

work="$(mktemp -d)"
cleanup() {
  [[ -n "${pf_pid:-}" ]] && kill "$pf_pid" 2>/dev/null || true
  if [[ "${cluster_started:-0}" == 1 && "${KEEP:-0}" != 1 ]]; then
    echo "== cleanup (KEEP=1 to skip)"
    k -n "$NS" delete activemqartemises.broker.amq.io --all --wait=true --timeout=120s >/dev/null 2>&1 || true
    h uninstall -n "$NS" artemis-operator --wait >/dev/null 2>&1 || true
    k delete ns "$NS" --wait=true --timeout=180s >/dev/null 2>&1 || true
    k get crd -o name | grep '\.broker\.amq\.io$' | xargs -r kubectl --context "$CTX" delete >/dev/null 2>&1 || true
  fi
  [[ "${locked:-0}" == 1 ]] && rm -rf "$LOCK_DIR/artemis"
  rm -rf "$work"
}
trap cleanup EXIT

echo "== image checks: $REF"
docker image inspect "$REF" >/dev/null 2>&1 || fail "image $REF not found; run make build first"

user=$(docker image inspect -f '{{.Config.User}}' "$REF")
[[ "$user" == "65532:65532" ]] && pass "runs as $user" || fail "user is '$user'"

ep=$(docker image inspect -f '{{json .Config.Entrypoint}}' "$REF")
[[ "$ep" == "[\"$BIN/entrypoint\"]" ]] && pass "entrypoint $ep (exec form, literal path)" || fail "entrypoint $ep"
grep -q '\$' <<<"$ep" && fail "unexpanded variable in entrypoint"

for kv in "version=$UPSTREAM_VERSION" "revision=$UPSTREAM_COMMIT" "licenses=$UPSTREAM_LICENSE" "source=$UPSTREAM_REPO"; do
  got=$(docker image inspect -f "{{index .Config.Labels \"org.opencontainers.image.${kv%%=*}\"}}" "$REF")
  [[ "$got" == "${kv#*=}" ]] || fail "label ${kv%%=*}='$got'"
done
base_digest=$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.base.digest"}}' "$REF")
[[ "$base_digest" == "${BASE_RUNTIME#*@}" ]] || fail "base.digest label '$base_digest'"
pass "OCI labels (version, revision, licenses, source, base.digest)"

env_json=$(docker image inspect -f '{{json .Config.Env}}' "$REF")
for e in BROKER_NAME=activemq-artemis USER_NAME=activemq-artemis-operator USER_HOME=/home/activemq-artemis-operator "OPERATOR=$BIN/activemq-artemis-operator"; do
  grep -qF "\"$e\"" <<<"$env_json" || fail "env $e missing"
done
pass "upstream env vars kept (BROKER_NAME, USER_NAME, USER_HOME, OPERATOR)"

cid=$(docker create "$REF")
docker export "$cid" | tar -tv > "$work/files"
docker cp -q "$cid:$BIN/activemq-artemis-operator" "$work/operator"
docker rm "$cid" >/dev/null
grep -qE " home/activemq-artemis-operator/bin/entrypoint -> activemq-artemis-operator$" "$work/files" \
  && pass "$BIN/entrypoint is a symlink to the operator binary (path used by chart/manifests)" \
  || fail "entrypoint symlink missing"
if awk '{print $NF}' "$work/files" | grep -qE '^(bin|usr/bin|sbin|usr/sbin)/(sh|bash|ash|busybox|apk|git|go|gcc)$'; then
  fail "shell/tooling present: $(awk '{print $NF}' "$work/files" | grep -E '^(bin|usr/bin|sbin|usr/sbin)/(sh|bash|ash|busybox|apk|git|go|gcc)$' | tr '\n' ' ')"
fi
pass "no shell, apk, git, go or gcc in the filesystem"
if docker run --rm --entrypoint /bin/sh "$REF" -c true >/dev/null 2>&1; then fail "/bin/sh runs"; fi
pass "docker run --entrypoint /bin/sh fails"

help=$(docker run --rm "$REF" --help 2>&1) && rc=0 || rc=$?
[[ $rc -eq 0 ]] && grep -q -- '-leader-elect' <<<"$help" \
  && pass "operator --help via the entrypoint path (exit 0; dynamic libs resolve)" || fail "--help rc=$rc: $help"

builder_ref="${CG_REGISTRY}/${CG_ORG}/${BASE_BUILDER%%[:@]*}@${BASE_BUILDER#*@}"
binfo=$(docker run --rm -v "$work:/b:ro" --entrypoint go "$builder_ref" version -m /b/operator)
grep -qE "vcs.revision=${UPSTREAM_COMMIT}" <<<"$binfo" || fail "build info lacks vcs.revision=$UPSTREAM_COMMIT"
grep -qE 'CGO_ENABLED=1' <<<"$binfo" || fail "build info lacks CGO_ENABLED=1"
needed=$(docker run --rm -v "$work:/b:ro" --entrypoint sh "$builder_ref" -c 'readelf -d /b/operator 2>/dev/null | sed -n "s/.*Shared library: \[\(.*\)\]/\1/p" | tr "\n" " "')
pass "build info: $(head -1 <<<"$binfo" | awk '{print $2}'), vcs.revision=${UPSTREAM_COMMIT:0:12}, CGO_ENABLED=1; NEEDED: ${needed:-?}"

[[ "${SKIP_CLUSTER:-0}" == 1 ]] && { echo "SKIP_CLUSTER=1, stopping here"; exit 0; }

echo "== cluster tests (context: $CTX, broker: $BROKER_IMAGE)"
k get nodes >/dev/null || fail "cannot reach context $CTX"
"$here/../../scripts/cluster-load.sh" "$CTX" "$REF" "$BROKER_IMAGE" "$INIT_IMAGE"   # refuses *prod* contexts; loads local images on kind
mkdir -p "$LOCK_DIR"
until mkdir "$LOCK_DIR/artemis" 2>/dev/null; do
  echo "  waiting for lock $LOCK_DIR/artemis (held by $(cat "$LOCK_DIR/artemis/owner" 2>/dev/null || echo '?'))"; sleep 15
done
echo "${LOCK_OWNER:-activemq-artemis-operator/test.sh}" > "$LOCK_DIR/artemis/owner"; locked=1
cluster_started=1

# Upstream chart at the same commit as the image, with only the image overridden.
git -C "$work" init -q src
git -C "$work/src" fetch -q --depth 1 "$UPSTREAM_REPO" "$UPSTREAM_COMMIT"
git -C "$work/src" -c advice.detachedHead=false checkout -q FETCH_HEAD
h upgrade --install artemis-operator "$work/src/helm-charts/arkmq-org-broker-operator" -n "$NS" --create-namespace \
  --set controllerManager.manager.image.repository="${REF%:*}" \
  --set controllerManager.manager.image.tag="${REF##*:}" \
  --set controllerManager.manager.image.pullPolicy=Never \
  --wait --timeout 3m >/dev/null
pass "upstream chart installed with image $REF (pullPolicy=Never)"

pod=$(k -n "$NS" get pod -l control-plane=controller-manager -o jsonpath='{.items[0].metadata.name}')
pod_image=$(k -n "$NS" get pod "$pod" -o jsonpath='{.status.containerStatuses[0].image}')
[[ "$pod_image" == *"$REF"* ]] && pass "pod $pod runs $pod_image" || fail "pod image $pod_image"
cmd=$(k -n "$NS" get pod "$pod" -o jsonpath='{.spec.containers[0].command[0]}')
pass "chart command '$cmd' runs via the symlink; readOnlyRootFilesystem=$(k -n "$NS" get pod "$pod" -o jsonpath='{.spec.containers[0].securityContext.readOnlyRootFilesystem}')"

for crd in activemqartemises activemqartemisaddresses activemqartemisscaledowns activemqartemissecurities; do
  k wait --for=condition=Established "crd/$crd.broker.amq.io" --timeout 60s >/dev/null || fail "crd $crd"
done
pass "CRDs established (ActiveMQArtemis, Address, ScaleDown, Security)"

kubectl --context "$CTX" -n "$NS" port-forward "pod/$pod" "$PORT:8081" >/dev/null 2>&1 & pf_pid=$!
for _ in $(seq 20); do curl -fsS "localhost:$PORT/healthz" >/dev/null 2>&1 && break; sleep 0.5; done
kill -0 "$pf_pid" 2>/dev/null || fail "port-forward exited (is $PORT already in use?)"
[[ "$(curl -fsS "localhost:$PORT/healthz")" == ok && "$(curl -fsS "localhost:$PORT/readyz")" == ok ]] \
  && pass "/healthz and /readyz return ok" || fail "health endpoints"
kill "$pf_pid"; wait "$pf_pid" 2>/dev/null || true; unset pf_pid

k -n "$NS" apply -f - >/dev/null <<EOF
apiVersion: broker.amq.io/v1beta1
kind: ActiveMQArtemis
metadata: {name: smoke}
spec:
  deploymentPlan:
    size: 1
    image: ${BROKER_IMAGE}
    initImage: ${INIT_IMAGE}
EOF
echo "  waiting for the broker (first pull of the broker images can take a few minutes)"
k -n "$NS" wait activemqartemises.broker.amq.io/smoke --for=condition=Ready --timeout=600s >/dev/null \
  || { k -n "$NS" get activemqartemises.broker.amq.io smoke -o jsonpath='{.status.conditions}'; echo; fail "CR not Ready"; }
deployed=$(k -n "$NS" get activemqartemises.broker.amq.io smoke -o jsonpath='{.status.conditions[?(@.type=="Deployed")].status}')
[[ "$deployed" == True ]] && pass "ActiveMQArtemis reconciled: Deployed=True, Ready=True" || fail "Deployed=$deployed"

bpod=smoke-ss-0
bimg=$(k -n "$NS" get pod "$bpod" -o jsonpath='{.spec.containers[0].image}')
[[ "$bimg" == "$BROKER_IMAGE" ]] && pass "broker pod $bpod runs $bimg" || fail "broker image $bimg"
blogs=$(k -n "$NS" logs "$bpod" -c smoke-container 2>/dev/null || k -n "$NS" logs "$bpod")
grep -qE 'AMQ221007|Server is now active' <<<"$blogs" && pass "broker started (AMQ221007 Server is now active)" \
  || fail "broker never became active"

restarts=$(k -n "$NS" get pod "$pod" -o jsonpath='{.status.containerStatuses[0].restartCount}')
[[ "$restarts" == 0 ]] && pass "no operator restarts" || fail "$restarts operator restarts"

echo "== all tests passed"
