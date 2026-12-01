#!/usr/bin/env bash
# Smoke and functional tests for local/postgis-cloudnative-pg.
#
#   1. image checks: user, labels, extension files where pg_config expects them, packages
#      recorded in the apk database, no package manager
#   2. standalone: start PostgreSQL, CREATE EXTENSION for every bundled extension,
#      postgis_full_version() and a geometry query
#   3. cluster: the CloudNativePG operator (upstream release manifest, Chainguard operator image),
#      a Cluster using this image, then CREATE EXTENSION postgis through the primary
#
# The cluster step only ever uses the OrbStack context and takes the "cnpg" lock.
# Set KEEP=1 to leave everything installed (the lock is still released).
set -euo pipefail

: "${CG_ORG:?set CG_ORG}"
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=versions.env
: "${CG_REGISTRY:=cgr.dev}"
source "$here/versions.env"
REF="${LOCAL_REF:-local/postgis-cloudnative-pg:${UPSTREAM_VERSION}}"
OPERATOR="${CG_REGISTRY}/${CG_ORG}/${TEST_CNPG_OPERATOR%%:*}@${TEST_CNPG_OPERATOR#*@}"
# Kube context: defaults to orbstack; override with KUBE_CONTEXT (e.g. kind-image-rebuilds).
CTX="${KUBE_CONTEXT:-orbstack}"
NS="${TEST_NAMESPACE:-postgis-test}"
LOCK_DIR="${LOCK_DIR:-${TMPDIR:-/tmp}/image-rebuild-locks}"
EXTENSIONS="postgis postgis_raster postgis_topology fuzzystrmatch address_standardizer address_standardizer_data_us"
k() { kubectl --context "$CTX" "$@"; }

pass() { printf '  \033[32mPASS\033[0m %s\n' "$*"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$*"; exit 1; }

work="$(mktemp -d)"
cname="postgis-smoke-$$"
cleanup() {
  docker rm -f "$cname" >/dev/null 2>&1 || true
  if [[ "${cluster_started:-0}" == 1 && "${KEEP:-0}" != 1 ]]; then
    echo "== cleanup (KEEP=1 to skip)"
    k delete ns "$NS" --wait=true --timeout=180s >/dev/null 2>&1 || true
    [[ -f "$work/cnpg.yaml" ]] && k delete -f "$work/cnpg.yaml" --wait=true --timeout=180s >/dev/null 2>&1 || true
  fi
  [[ "${locked:-0}" == 1 ]] && rm -rf "$LOCK_DIR/cnpg"
  rm -rf "$work"
}
trap cleanup EXIT

sql_checks() {  # $1 = command prefix that runs psql
  local out
  out=$("$@" -v ON_ERROR_STOP=1 -Atc "$(for e in $EXTENSIONS; do printf 'CREATE EXTENSION IF NOT EXISTS %s; ' "$e"; done)
    SELECT postgis_full_version();
    SELECT ST_AsText(ST_Transform(ST_SetSRID(ST_MakePoint(151.2093, -33.8688), 4326), 3857));
    SELECT extname || '=' || extversion FROM pg_extension WHERE extname <> 'plpgsql' ORDER BY 1;" 2>&1) \
    || { echo "$out"; return 1; }
  echo "$out"
}

echo "== image checks: $REF"
docker image inspect "$REF" >/dev/null 2>&1 || fail "image $REF not found; run make build first"

user=$(docker image inspect -f '{{.Config.User}}' "$REF")
[[ "$user" == 26 ]] && pass "runs as UID $user (CloudNativePG default postgresUID)" || fail "user is '$user'"

for kv in "version=$UPSTREAM_VERSION" "revision=$UPSTREAM_COMMIT" "source=$UPSTREAM_REPO"; do
  got=$(docker image inspect -f "{{index .Config.Labels \"org.opencontainers.image.${kv%%=*}\"}}" "$REF")
  [[ "$got" == "${kv#*=}" ]] || fail "label ${kv%%=*}='$got'"
done
base_digest=$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.base.digest"}}' "$REF")
[[ "$base_digest" == "${BASE_RUNTIME#*@}" ]] || fail "base.digest label '$base_digest'"
pass "OCI labels (version, revision, source, base.digest)"

docker run --rm --entrypoint sh "$REF" -c '
  set -e
  lib=$(pg_config --pkglibdir); ext=$(pg_config --sharedir)/extension
  for f in "$lib/postgis-3.so" "$lib/postgis_raster-3.so" "$lib/postgis_topology-3.so" "$lib/address_standardizer.so" \
           "$ext/postgis.control" "$ext/address_standardizer_data_us.control"; do test -f "$f"; done
  echo "$lib $ext"' > "$work/paths" || fail "extension files missing from pg_config paths"
pass "extension files in pg_config paths ($(cat "$work/paths"))"

docker run --rm --entrypoint cat "$REF" /usr/lib/apk/db/installed > "$work/installed"
for p in postgis-18 address-standardizer-18 geos-3.15 gdal proj postgresql-18; do
  grep -qx "P:$p" "$work/installed" || fail "package $p not in the apk database"
done
grep -qx 'P:geos-3.11' "$work/installed" && fail "geos-3.11 installed (postgis-3.so needs GEOS >= 3.15)"
pass "postgis-18, address-standardizer-18, geos-3.15, gdal, proj recorded in /usr/lib/apk/db/installed (visible to scanners)"

cid=$(docker create "$REF"); docker export "$cid" | tar -t > "$work/files"; docker rm "$cid" >/dev/null
grep -qE '^(usr/)?s?bin/apk$' "$work/files" && fail "apk present in the runtime image"
grep -qE '^usr/bin/(gcc|git|go|make)$' "$work/files" && fail "build tools present"
pass "no apk or build tools (sh/bash come from the base, for docker-entrypoint.sh)"

echo "== standalone PostgreSQL"
docker run -d --name "$cname" -e POSTGRES_PASSWORD=smoke "$REF" >/dev/null
for _ in $(seq 60); do docker exec "$cname" pg_isready -q 2>/dev/null && break; sleep 1; done
docker exec "$cname" pg_isready -q || fail "postgres did not start: $(docker logs "$cname" 2>&1 | tail -5)"
out=$(sql_checks docker exec "$cname" psql -U postgres) || fail "SQL checks failed: $out"
grep -q 'POSTGIS="3.7.0' <<<"$out" && pass "$(grep -o 'POSTGIS="[^"]*"' <<<"$out") $(grep -o 'GEOS="[^"]*"' <<<"$out") $(grep -o 'PROJ="[0-9.]*' <<<"$out")\"" || fail "$out"
grep -q '^POINT(16832' <<<"$out" && pass "ST_Transform 4326 -> 3857 works (PROJ database present)" || fail "transform: $out"
pass "extensions: $(grep '=' <<<"$out" | grep -v POSTGIS | tr '\n' ' ')"
docker rm -f "$cname" >/dev/null

[[ "${SKIP_CLUSTER:-0}" == 1 ]] && { echo "SKIP_CLUSTER=1, stopping here"; exit 0; }

echo "== cluster tests (context: $CTX)"
k get nodes >/dev/null || fail "cannot reach context $CTX"
"$here/../../scripts/cluster-load.sh" "$CTX" "$REF"   # refuses *prod* contexts; loads local images on kind
k get crd clusters.postgresql.cnpg.io >/dev/null 2>&1 && fail "CloudNativePG CRDs already installed; refusing to touch an existing install"
mkdir -p "$LOCK_DIR"
until mkdir "$LOCK_DIR/cnpg" 2>/dev/null; do
  echo "  waiting for lock $LOCK_DIR/cnpg (held by $(cat "$LOCK_DIR/cnpg/owner" 2>/dev/null || echo '?'))"; sleep 15
done
echo "${LOCK_OWNER:-postgis-cloudnative-pg/test.sh}" > "$LOCK_DIR/cnpg/owner"; locked=1
cluster_started=1

# Upstream release manifest, checksum verified. Two changes: the operator image becomes the
# Chainguard one, and Always becomes IfNotPresent, so the node uses the image pre-pulled with
# docker (OrbStack shares docker's image store) and needs no cgr.dev pull secret.
cnpg_url="$CNPG_MANIFEST_URL"
[[ -n "${GITHUB_MIRROR:-}" ]] && cnpg_url="${cnpg_url/#https:\/\/github.com/$GITHUB_MIRROR}"
curl -fsSL -o "$work/cnpg-upstream.yaml" "$cnpg_url"
echo "$CNPG_MANIFEST_SHA256  $work/cnpg-upstream.yaml" | shasum -a 256 -c - >/dev/null || fail "CNPG manifest checksum mismatch"
docker pull -q "$OPERATOR" >/dev/null
"$here/../../scripts/cluster-load.sh" "$CTX" "$OPERATOR"
sed -e "s#${CNPG_UPSTREAM_OPERATOR_IMAGE}#${OPERATOR}#g" -e 's#imagePullPolicy: Always#imagePullPolicy: IfNotPresent#' \
  "$work/cnpg-upstream.yaml" > "$work/cnpg.yaml"
k apply --server-side -f "$work/cnpg.yaml" >/dev/null
k -n cnpg-system rollout status deploy/cnpg-controller-manager --timeout=180s >/dev/null || fail "operator not ready"
op_img=$(k -n cnpg-system get deploy cnpg-controller-manager -o jsonpath='{.spec.template.spec.containers[0].image}')
pass "CloudNativePG operator ready ($op_img)"

k create ns "$NS" >/dev/null
# The webhook can take a moment to start serving after the rollout.
for _ in $(seq 20); do
  k -n "$NS" apply -f - >/dev/null 2>&1 <<EOF && break
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata: {name: postgis}
spec:
  instances: 1
  imageName: ${REF}
  imagePullPolicy: Never
  storage: {size: 1Gi}
  bootstrap:
    initdb:
      database: app
      owner: app
      postInitApplicationSQL:
        - CREATE EXTENSION postgis
EOF
  sleep 3
done
k -n "$NS" get cluster.postgresql.cnpg.io postgis >/dev/null 2>&1 || fail "could not create Cluster"
k -n "$NS" wait cluster.postgresql.cnpg.io/postgis --for=condition=Ready --timeout=420s >/dev/null \
  || { k -n "$NS" get cluster.postgresql.cnpg.io postgis -o jsonpath='{.status.phase}: {.status.phaseReason}'; echo; fail "Cluster not Ready"; }
pass "Cluster Ready: $(k -n "$NS" get cluster.postgresql.cnpg.io postgis -o jsonpath='{.status.phase}')"

pod_img=$(k -n "$NS" get pod postgis-1 -o jsonpath='{.spec.containers[0].image}')
[[ "$pod_img" == "$REF" ]] && pass "instance pod postgis-1 runs $pod_img" || fail "pod image $pod_img"

out=$(sql_checks k -n "$NS" exec postgis-1 -c postgres -- psql -d app) || fail "SQL checks in cluster failed: $out"
grep -q 'POSTGIS="3.7.0' <<<"$out" && pass "in cluster (db app, postgis created by postInitApplicationSQL): $(grep -o 'POSTGIS="[^"]*"' <<<"$out")" || fail "$out"

echo "== all tests passed"
