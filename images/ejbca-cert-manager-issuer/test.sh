#!/usr/bin/env bash
# Smoke and functional tests for local/ejbca-cert-manager-issuer.
#
#   1. image checks: user, entrypoint, labels, no shell or package manager, --help, build info
#   2. cluster: Chainguard cert-manager chart plus the upstream issuer chart (image overridden),
#      CRDs established, /healthz and /readyz, and an Issuer reconciled to a Ready condition.
#
# The cluster step only ever uses the OrbStack context. Set KEEP=1 to leave everything installed.
set -euo pipefail

: "${CG_ORG:?set CG_ORG}"
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=versions.env
: "${CG_REGISTRY:=cgr.dev}"
source "$here/versions.env"
REF="${LOCAL_REF:-local/ejbca-cert-manager-issuer:${UPSTREAM_VERSION}}"
# Kube context: defaults to orbstack; override with KUBE_CONTEXT (e.g. kind-image-rebuilds).
CTX="${KUBE_CONTEXT:-orbstack}"
NS=ejbca-issuer
CM_NS=cert-manager
k() { kubectl --context "$CTX" "$@"; }
h() { helm --kube-context "$CTX" "$@"; }

pass() { printf '  \033[32mPASS\033[0m %s\n' "$*"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$*"; exit 1; }

work="$(mktemp -d)"
cleanup() {
  [[ -n "${pf_pid:-}" ]] && kill "$pf_pid" 2>/dev/null || true
  if [[ "${KEEP:-0}" != 1 && "${cluster_started:-0}" == 1 ]]; then
    echo "== cleanup (KEEP=1 to skip)"
    h uninstall -n "$NS" ejbca-issuer --wait >/dev/null 2>&1 || true
    k delete ns "$NS" --wait=false >/dev/null 2>&1 || true
    k delete crd issuers.ejbca-issuer.keyfactor.com clusterissuers.ejbca-issuer.keyfactor.com >/dev/null 2>&1 || true
    if [[ "${cm_installed_here:-0}" == 1 ]]; then
      h uninstall -n "$CM_NS" cert-manager --wait >/dev/null 2>&1 || true
      k delete ns "$CM_NS" --wait=false >/dev/null 2>&1 || true
      k get crd -o name | grep '\.cert-manager\.io$' | xargs -r kubectl --context "$CTX" delete >/dev/null 2>&1 || true
    fi
  fi
  rm -rf "$work"
}
trap cleanup EXIT

echo "== image checks: $REF"
docker image inspect "$REF" >/dev/null 2>&1 || fail "image $REF not found; run make build first"

user=$(docker image inspect -f '{{.Config.User}}' "$REF")
[[ "$user" == "65532:65532" ]] && pass "runs as $user" || fail "user is '$user'"

ep=$(docker image inspect -f '{{json .Config.Entrypoint}}' "$REF")
[[ "$ep" == '["/manager"]' ]] && pass "entrypoint $ep (exec form)" || fail "entrypoint $ep"

for kv in "version=$UPSTREAM_VERSION" "revision=$UPSTREAM_COMMIT" "licenses=$UPSTREAM_LICENSE" "source=$UPSTREAM_REPO"; do
  got=$(docker image inspect -f "{{index .Config.Labels \"org.opencontainers.image.${kv%%=*}\"}}" "$REF")
  [[ "$got" == "${kv#*=}" ]] || fail "label ${kv%%=*}='$got'"
done
base_digest=$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.base.digest"}}' "$REF")
[[ "$base_digest" == "${BASE_RUNTIME#*@}" ]] || fail "base.digest label '$base_digest'"
pass "OCI labels (version, revision, licenses, source, base.digest)"

cid=$(docker create "$REF")
docker export "$cid" | tar -t > "$work/files"
docker cp -q "$cid:/manager" "$work/manager"
docker rm "$cid" >/dev/null
if grep -qE '^(bin|usr/bin|sbin|usr/sbin)/(sh|bash|ash|busybox|apk|git|go)$' "$work/files"; then
  fail "shell/tooling present: $(grep -E '^(bin|usr/bin|sbin|usr/sbin)/(sh|bash|ash|busybox|apk|git|go)$' "$work/files" | tr '\n' ' ')"
fi
pass "no shell, apk, git or go in the filesystem ($(grep -cv '/$' "$work/files") files)"
if docker run --rm --entrypoint /bin/sh "$REF" -c true >/dev/null 2>&1; then fail "/bin/sh runs"; fi
pass "docker run --entrypoint /bin/sh fails"

help=$(docker run --rm "$REF" --help 2>&1) && rc=0 || rc=$?
[[ $rc -eq 0 ]] && grep -q -- '-health-probe-bind-address' <<<"$help" \
  && pass "/manager --help (exit 0, flags listed)" || fail "--help rc=$rc: $help"

# The binary has no --version flag, so read the Go build info with the pinned builder image.
builder_ref="${CG_REGISTRY}/${CG_ORG}/${BASE_BUILDER%%[:@]*}@${BASE_BUILDER#*@}"
binfo=$(docker run --rm -v "$work:/b:ro" --entrypoint go "$builder_ref" version -m /b/manager)
grep -qE "vcs.revision=${UPSTREAM_COMMIT}" <<<"$binfo" || fail "build info lacks vcs.revision=$UPSTREAM_COMMIT"
grep -qE 'CGO_ENABLED=0' <<<"$binfo" || fail "build info lacks CGO_ENABLED=0"
pass "build info: $(head -1 <<<"$binfo" | awk '{print $2}'), vcs.revision=${UPSTREAM_COMMIT:0:12}, CGO_ENABLED=0"

[[ "${SKIP_CLUSTER:-0}" == 1 ]] && { echo "SKIP_CLUSTER=1, stopping here"; exit 0; }

echo "== cluster tests (context: $CTX)"
k get nodes >/dev/null || fail "cannot reach context $CTX"
"$here/../../scripts/cluster-load.sh" "$CTX" "$REF"   # refuses *prod* contexts; loads local images on kind
cluster_started=1

# cert-manager from the Chainguard chart. Images are pre-pulled with docker so the OrbStack
# node, which shares docker's image store, needs no pull secret. Helm reads docker's credential
# helpers for the chart pull.
chart_ref="${CERT_MANAGER_CHART}"
if h status -n "$CM_NS" cert-manager >/dev/null 2>&1; then
  pass "cert-manager already installed, reusing it"
else
  h pull "$chart_ref" --version "$CERT_MANAGER_CHART_VERSION" -d "$work" --registry-config "$HOME/.docker/config.json" >/dev/null
  h template cm "$work"/cert-manager-*.tgz --set crds.enabled=true \
    | grep -oE 'image: "?[^" ]+' | awk '{print $2}' | tr -d '"' | sort -u > "$work/cm-images"
  while read -r img; do docker pull -q "$img" >/dev/null; done < "$work/cm-images"
  # shellcheck disable=SC2046
  "$here/../../scripts/cluster-load.sh" "$CTX" $(cat "$work/cm-images")
  h install cert-manager "$work"/cert-manager-*.tgz -n "$CM_NS" --create-namespace \
    --set crds.enabled=true --wait --timeout 5m >/dev/null
  cm_installed_here=1
  pass "cert-manager $CERT_MANAGER_CHART_VERSION installed from $chart_ref ($(wc -l < "$work/cm-images" | tr -d ' ') Chainguard images)"
fi

# Upstream issuer chart at the same commit as the image, with only the image overridden.
git -C "$work" init -q src
git -C "$work/src" fetch -q --depth 1 "$UPSTREAM_REPO" "$UPSTREAM_COMMIT"
git -C "$work/src" -c advice.detachedHead=false checkout -q FETCH_HEAD
h upgrade --install ejbca-issuer "$work/src/deploy/charts/ejbca-cert-manager-issuer" -n "$NS" --create-namespace \
  --set image.repository="${REF%:*}" --set image.tag="${REF##*:}" --set image.pullPolicy=Never \
  --wait --timeout 3m >/dev/null
pass "upstream chart installed with image ${REF} (pullPolicy=Never)"

pod=$(k -n "$NS" get pod -l app.kubernetes.io/name=ejbca-cert-manager-issuer -o jsonpath='{.items[0].metadata.name}')
pod_image=$(k -n "$NS" get pod "$pod" -o jsonpath='{.status.containerStatuses[0].image}')
[[ "$pod_image" == *"${REF}"* ]] && pass "pod $pod runs $pod_image" || fail "pod image $pod_image"
uid=$(k -n "$NS" get pod "$pod" -o jsonpath='{.spec.securityContext.runAsUser}{.spec.containers[0].securityContext.runAsUser}')
pass "pod securityContext runAsUser='${uid:-image default 65532}'"

for crd in issuers.ejbca-issuer.keyfactor.com clusterissuers.ejbca-issuer.keyfactor.com; do
  k wait --for=condition=Established "crd/$crd" --timeout 60s >/dev/null || fail "crd $crd"
done
pass "CRDs Issuer and ClusterIssuer established"

# kubectl is called directly (not via k) so $! is the kubectl process itself.
kubectl --context "$CTX" -n "$NS" port-forward "pod/$pod" 18081:8081 >/dev/null 2>&1 & pf_pid=$!
for _ in $(seq 20); do curl -fsS localhost:18081/healthz >/dev/null 2>&1 && break; sleep 0.5; done
kill -0 "$pf_pid" 2>/dev/null || fail "port-forward exited (is 18081 already in use?)"
[[ "$(curl -fsS localhost:18081/healthz)" == ok && "$(curl -fsS localhost:18081/readyz)" == ok ]] \
  && pass "/healthz and /readyz return ok" || fail "health endpoints"
kill "$pf_pid"; wait "$pf_pid" 2>/dev/null || true; unset pf_pid

# Reconcile an Issuer pointing at an unreachable EJBCA, authenticating with a throwaway
# self-signed client cert. The controller must load the secret, attempt the EJBCA health check
# and set Ready=False. A real EJBCA and Ready=True arrive with image 6.
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=smoke-test" \
  -keyout "$work/tls.key" -out "$work/tls.crt" >/dev/null 2>&1
k -n "$NS" create secret tls ejbca-test-auth --cert "$work/tls.crt" --key "$work/tls.key" \
  --dry-run=client -o yaml | k apply -f - >/dev/null
k -n "$NS" apply -f - >/dev/null <<EOF
apiVersion: ejbca-issuer.keyfactor.com/v1alpha1
kind: Issuer
metadata: {name: smoke}
spec:
  hostname: ejbca.invalid
  ejbcaSecretName: ejbca-test-auth
  certificateAuthorityName: ManagementCA
  certificateProfileName: ENDUSER
  endEntityProfileName: EMPTY
EOF
for _ in $(seq 30); do
  status=$(k -n "$NS" get issuers.ejbca-issuer.keyfactor.com smoke -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  [[ "$status" == False || "$status" == True ]] && break; sleep 1
done
msg=$(k -n "$NS" get issuers.ejbca-issuer.keyfactor.com smoke -o jsonpath='{.status.conditions[?(@.type=="Ready")].message}')
[[ "$status" == False ]] && grep -qiE 'health|ejbca.invalid|no such host|dial' <<<"$msg" \
  && pass "Issuer reconciled to the EJBCA health check: Ready=False (${msg:0:100})" \
  || fail "Issuer not reconciled as expected (status='$status', message='$msg')"

restarts=$(k -n "$NS" get pod "$pod" -o jsonpath='{.status.containerStatuses[0].restartCount}')
[[ "$restarts" == 0 ]] && pass "no container restarts" || fail "$restarts restarts"
logs=$(k -n "$NS" logs "$pod")
workers=$(grep -c 'Starting workers' <<<"$logs" || true)
[[ "$workers" -ge 3 ]] && pass "controllers started (issuer, clusterissuer, certificaterequest)" \
  || fail "only $workers controllers started"

echo "== all tests passed"
