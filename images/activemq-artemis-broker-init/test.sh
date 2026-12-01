#!/usr/bin/env bash
# Smoke and functional tests for local/activemq-artemis-broker-init.
#
#   1. image checks: user, workdir, labels, env, no git/apk/pip, Python stack, yacfg, script layout
#   2. yacfg against the operator's profile (artemis/2.21.0) with a sample tune file; with
#      COMPARE_UPSTREAM=1 (default) the output must be byte-identical to the upstream image's
#   3. upstream's own security_config_test.py suite
#   4. cluster: our operator, broker and init images together on OrbStack. Runs the operator's
#      test.sh with our images, then reconciles addressSettings (the init container's yacfg path),
#      checks the generated broker.xml and sends messages through the pod. Takes the "artemis" lock.
#
# SKIP_CLUSTER=1 stops after step 3. KEEP=1 leaves the cluster resources in place.
set -euo pipefail

: "${CG_ORG:?set CG_ORG}"
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
# shellcheck source=versions.env
: "${CG_REGISTRY:=cgr.dev}"
source "$here/versions.env"
REF="${LOCAL_REF:-local/activemq-artemis-broker-init:${UPSTREAM_VERSION}}"
BROKER_REF="${BROKER_IMAGE}"
OPERATOR_DIR="$root/images/activemq-artemis-operator"
# Kube context: defaults to orbstack; override with KUBE_CONTEXT (e.g. kind-image-rebuilds).
CTX="${KUBE_CONTEXT:-orbstack}"
NS=artemis-init-test
LOCK_DIR="${LOCK_DIR:-${TMPDIR:-/tmp}/image-rebuild-locks}"
k() { kubectl --context "$CTX" "$@"; }
h() { helm --kube-context "$CTX" "$@"; }

pass() { printf '  \033[32mPASS\033[0m %s\n' "$*"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$*"; exit 1; }

work="$(mktemp -d)"
cleanup() {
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

inspect() { docker image inspect -f "$1" "$REF"; }

echo "== image checks: $REF"
docker image inspect "$REF" >/dev/null 2>&1 || fail "image $REF not found; run make build first"
[[ "$(inspect '{{.Config.User}}')" == "185:0" ]] && pass "USER 185:0 (upstream contract)" || fail "user $(inspect '{{.Config.User}}')"
[[ "$(inspect '{{.Config.WorkingDir}}')" == "/tmp/remote_source/app" ]] && pass "WORKDIR /tmp/remote_source/app (as upstream)" || fail "workdir"
[[ "$(inspect '{{json .Config.Cmd}}')" == '["/opt/amq/bin/launch.sh","start"]' ]] && pass "CMD inherited from the broker image" || fail "cmd"
for kv in "version=$UPSTREAM_VERSION" "revision=$UPSTREAM_COMMIT" "licenses=$UPSTREAM_LICENSE" "source=$UPSTREAM_REPO" \
          "base.name=$BROKER_REF"; do
  got=$(inspect "{{index .Config.Labels \"org.opencontainers.image.${kv%%=*}\"}}")
  [[ "$got" == "${kv#*=}" ]] || fail "label ${kv%%=*}='$got'"
done
[[ "$(inspect '{{index .Config.Labels "org.opencontainers.image.base.digest"}}')" == sha256:* ]] || fail "base.digest label"
pass "OCI labels (version, revision, licenses, source, base.name, base.digest)"
inspect '{{range .Config.Env}}{{.}}{{"\n"}}{{end}}' | grep -qxF "REMOTE_SOURCE_URL=${YACFG_REPO}.git#${YACFG_COMMIT}" \
  && pass "REMOTE_SOURCE_URL as upstream" || fail "REMOTE_SOURCE_URL"

cid=$(docker create "$REF")
docker export "$cid" | tar -t > "$work/files"
docker rm "$cid" >/dev/null
if grep -cE '^(s?bin|usr/s?bin|usr/local/bin)/(apk|git|pip3?|gcc|make)$' "$work/files" >/dev/null; then
  fail "tooling present: $(grep -E '^(s?bin|usr/s?bin|usr/local/bin)/(apk|git|pip3?|gcc|make)$' "$work/files" | tr '\n' ' ')"
fi
grep -cE '^tmp/remote_source/app/.+' "$work/files" >/dev/null && fail "yacfg source shipped in /tmp/remote_source/app"
pass "no apk, git, pip or compilers; no yacfg source or .git shipped"

out=$(docker run --rm --entrypoint bash "$REF" -c '
  python3 -c "import sys, jinja2, yaml; print(sys.version.split()[0], jinja2.__version__, yaml.__version__)"
  yacfg --version 2>&1 | tail -1
  python3 -m pip --version >/dev/null 2>&1 && echo pip-present || echo no-pip
  stat -c "%U:%G %a" /opt/amq-broker/script/default.sh /opt/amq-broker/script/cfg/config-security.sh')
pass "python/jinja2/pyyaml: $(sed -n 1p <<<"$out")"
[[ "$(sed -n 2p <<<"$out")" == "0.9.3" ]] && pass "yacfg --version 0.9.3 (as upstream)" || fail "yacfg: $out"
[[ "$(sed -n 3p <<<"$out")" == "no-pip" ]] || fail "pip importable in the final image"
[[ "$(sed -n 4,5p <<<"$out" | tr '\n' ' ')" == "root:root 755 root:root 755 " ]] \
  && pass "/opt/amq-broker/script root-owned, modes as upstream" || fail "script perms: $(sed -n 4,5p <<<"$out")"

echo "== yacfg (artemis/2.21.0/default_with_user_address_settings.yaml.jinja2)"
mkdir -p "$work/yt"
cat > "$work/yt/broker.yaml" <<'EOF'
user_address_settings:
- match: '#'
  dead_letter_address: DLQ
  expiry_address: ExpiryQueue
  max_size_bytes: 100mb
  address_full_policy: PAGE
  redelivery_delay: 500
  auto_create_queues: true
- match: orders.#
  dead_letter_address: ORDERS.DLQ
  max_delivery_attempts: 5
  slow_consumer_policy: NOTIFY
EOF
cat > "$work/yt/run.sh" <<'EOF'
set -e
mkdir -p /tmp/out
yacfg --profile artemis/2.21.0/default_with_user_address_settings.yaml.jinja2 --tune /yt/broker.yaml \
  --extra-properties '{"journal_type":"NIO"}' --output /tmp/out >/tmp/log 2>&1 || { cat /tmp/log; exit 1; }
cd /tmp/out && for f in $(ls | sort); do echo "$(sha256sum < "$f" | cut -d' ' -f1) $f"; done
grep -c '<address-setting match="orders.#">' broker.xml >/dev/null
EOF
docker run --rm -v "$work/yt:/yt:ro" --entrypoint bash "$REF" /yt/run.sh > "$work/ours.yacfg" || fail "yacfg run: $(cat "$work/ours.yacfg")"
pass "yacfg rendered $(wc -l < "$work/ours.yacfg" | tr -d ' ') files, broker.xml carries the tuned address settings"
if [[ "${COMPARE_UPSTREAM:-1}" == 1 ]]; then
  docker pull -q "$UPSTREAM_IMAGE" >/dev/null
  docker run --rm -v "$work/yt:/yt:ro" --entrypoint bash "$UPSTREAM_IMAGE" /yt/run.sh > "$work/up.yacfg"
  diff "$work/up.yacfg" "$work/ours.yacfg" >/dev/null && pass "output byte-identical to $UPSTREAM_IMAGE (jinja2 2.11.3/PyYAML 5.4.1)" \
    || fail "yacfg output differs from upstream: $(diff "$work/up.yacfg" "$work/ours.yacfg")"
fi

res=$(docker run --rm --entrypoint bash "$REF" -c 'cp -r /opt/amq-broker/script/cfg /tmp/cfg && cd /tmp/cfg && python3 -m unittest security_config_test 2>&1 | grep -E "^(OK|FAILED)" | tail -1')
[[ "$res" == OK ]] && pass "upstream security_config_test.py: OK" || fail "security tests: $res"

[[ "${SKIP_CLUSTER:-0}" == 1 ]] && { echo "SKIP_CLUSTER=1, stopping here"; exit 0; }

echo "== cluster: our operator + broker + init (context: $CTX)"
docker image inspect "$BROKER_REF" >/dev/null 2>&1 || fail "$BROKER_REF not in the local docker store"
mkdir -p "$LOCK_DIR"
until mkdir "$LOCK_DIR/artemis" 2>/dev/null; do
  echo "  waiting for lock $LOCK_DIR/artemis (held by $(cat "$LOCK_DIR/artemis/owner" 2>/dev/null || echo '?'))"; sleep 15
done
echo "activemq-artemis-broker-init/test.sh" > "$LOCK_DIR/artemis/owner"; locked=1
cluster_started=1

# The operator's own test, with our broker and init images. We hold the shared lock, so it gets
# a private lock dir, and KEEP=1 leaves the deployment for the checks below.
if ! CG_ORG="$CG_ORG" BROKER_IMAGE="$BROKER_REF" INIT_IMAGE="$REF" TEST_NAMESPACE="$NS" KEEP=1 \
     LOCK_DIR="$work/locks" LOCK_OWNER="activemq-artemis-broker-init/test.sh" \
     "$OPERATOR_DIR/test.sh" > "$work/operator.log" 2>&1; then
  sed 's/^/  | /' "$work/operator.log" | tail -30
  fail "operator test.sh failed with our images"
fi
sed -n '/== cluster tests/,$p' "$work/operator.log" | sed 's/^/  | /'
pass "operator test.sh passed with BROKER_IMAGE=$BROKER_REF INIT_IMAGE=$REF"

# Address settings make the operator run yacfg in the init container.
gen0=$(k -n "$NS" get sts smoke-ss -o jsonpath='{.metadata.generation}')
k -n "$NS" patch activemqartemises.broker.amq.io smoke --type merge -p '{
  "spec": {"addressSettings": {"applyRule": "merge_all", "addressSetting": [
    {"match": "orders.#", "deadLetterAddress": "ORDERS.DLQ", "maxDeliveryAttempts": 5}]}}}' >/dev/null
echo "  waiting for the broker to roll out with address settings"
for _ in $(seq 60); do
  [[ "$(k -n "$NS" get sts smoke-ss -o jsonpath='{.metadata.generation}')" -gt "$gen0" ]] && break; sleep 2
done
k -n "$NS" rollout status sts/smoke-ss --timeout=300s >/dev/null || fail "statefulset did not roll out"
k -n "$NS" wait pod/smoke-ss-0 --for=condition=Ready --timeout=300s >/dev/null || fail "broker pod not Ready after addressSettings"
iimg=$(k -n "$NS" get pod smoke-ss-0 -o jsonpath='{.spec.initContainers[0].image}')
[[ "$iimg" == "$REF" ]] && pass "init container runs $iimg" || fail "init container image $iimg"
init_logs=$(k -n "$NS" logs smoke-ss-0 -c smoke-container-init 2>/dev/null || true)
grep -c 'yacfg' <<<"$init_logs" >/dev/null && pass "init container ran yacfg" || fail "no yacfg in init logs: $(tail -20 <<<"$init_logs")"
k -n "$NS" exec smoke-ss-0 -c smoke-container -- grep -c 'address-setting match="orders.#"' /home/jboss/amq-broker/etc/broker.xml >/dev/null \
  && pass "broker.xml in the pod carries the orders.# address setting" || fail "address setting missing from broker.xml"

msgs=$(k -n "$NS" exec smoke-ss-0 -c smoke-container -- bash -c '
  A=/home/jboss/amq-broker/bin/artemis; U="--user $AMQ_USER --password $AMQ_PASSWORD --url tcp://$(hostname -f):61616";
  $A producer $U --destination queue://orders.test --message-count 50 2>&1 | grep -o "Produced: [0-9]* messages";
  $A consumer $U --destination queue://orders.test --message-count 50 2>&1 | grep -o "Consumed: [0-9]* messages" | tail -1')
grep -q 'Produced: 50' <<<"$msgs" && grep -q 'Consumed: 50' <<<"$msgs" && pass "producer/consumer in the operator-managed broker: 50 messages" \
  || fail "messaging in pod: $msgs"

echo "== all tests passed"
