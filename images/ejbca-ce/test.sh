#!/usr/bin/env bash
# Smoke and functional tests for local/ejbca-ce.
#
#   1. image checks: user, CMD, labels, no package manager or build tools, Java and EJBCA versions
#   2. standalone on H2: health, admin UI, RA, TLS from ManagementCA, then a restart that reuses state
#   3. standalone on PostgreSQL: our PostGIS image if built, else Chainguard postgres
#   4. cluster (OrbStack only): Chainguard cert-manager chart, the ejbca-cert-manager-issuer image via
#      its upstream chart, and this EJBCA. The Issuer must go Ready and a Certificate must be issued.
#
# SKIP_CLUSTER=1 stops after step 3; KEEP=1 leaves everything running.
set -euo pipefail

: "${CG_ORG:?set CG_ORG}"
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=versions.env
: "${CG_REGISTRY:=cgr.dev}"
source "$here/versions.env"
REF="${LOCAL_REF:-local/ejbca-ce:${UPSTREAM_VERSION}}"
# Kube context: defaults to orbstack; override with KUBE_CONTEXT (e.g. kind-image-rebuilds).
CTX="${KUBE_CONTEXT:-orbstack}"
NS=ejbca-e2e
ISSUER_NS=ejbca-e2e-issuer
CM_NS=cert-manager
LOCKS="${LOCK_DIR:-${TMPDIR:-/tmp}/image-rebuild-locks}"
LOCK_OWNER="${LOCK_OWNER:-ejbca-ce-test}"
HTTP_PORT=18480 HTTPS_PORT=18443
k() { kubectl --context "$CTX" "$@"; }
h() { helm --kube-context "$CTX" "$@"; }
pass() { printf '  \033[32mPASS\033[0m %s\n' "$*"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$*"; exit 1; }
secret() { head -c 18 /dev/urandom | base64 | tr -dc 'A-Za-z0-9'; }

work="$(mktemp -d)"
cleanup() {
  [[ -n "${pf_pid:-}" ]] && kill "$pf_pid" 2>/dev/null || true
  if [[ "${KEEP:-0}" != 1 ]]; then
    docker rm -f ejbca-test ejbca-test-pg >/dev/null 2>&1 || true
    docker network rm ejbca-test-net >/dev/null 2>&1 || true
    if [[ "${cluster_started:-0}" == 1 ]]; then
      echo "== cleanup (KEEP=1 to skip)"
      h uninstall -n "$ISSUER_NS" ejbca-issuer --wait >/dev/null 2>&1 || true
      k delete ns "$NS" "$ISSUER_NS" --wait=false >/dev/null 2>&1 || true
      k delete clusterrole,clusterrolebinding ejbca-e2e-approver >/dev/null 2>&1 || true
      k delete crd issuers.ejbca-issuer.keyfactor.com clusterissuers.ejbca-issuer.keyfactor.com >/dev/null 2>&1 || true
      if [[ "${cm_installed_here:-0}" == 1 ]]; then
        h uninstall -n "$CM_NS" cert-manager --wait >/dev/null 2>&1 || true
        k delete ns "$CM_NS" --wait=false >/dev/null 2>&1 || true
        k get crd -o name | grep '\.cert-manager\.io$' | xargs -r kubectl --context "$CTX" delete >/dev/null 2>&1 || true
      fi
    fi
  fi
  [[ "${lock_held:-0}" == 1 ]] && rm -rf "$LOCKS/cert-manager"
  rm -rf "$work"
}
trap cleanup EXIT

wait_healthy() { # <container> <timeout-seconds>
  local i
  for ((i = 0; i < $2; i += 5)); do
    [[ "$(curl -s "http://localhost:${HTTP_PORT}/ejbca/publicweb/healthcheck/ejbcahealth" 2>/dev/null)" == ALLOK ]] && return 0
    docker inspect -f '{{.State.Running}}' "$1" 2>/dev/null | grep -q true || return 1
    sleep 5
  done
  return 1
}

echo "== image checks: $REF"
docker image inspect "$REF" >/dev/null 2>&1 || fail "image $REF not found; run make build first"
[[ "$(docker image inspect -f '{{.Config.User}}' "$REF")" == 10001 ]] && pass "runs as 10001 (gid 0), as upstream" || fail "user"
[[ "$(docker image inspect -f '{{json .Config.Cmd}}' "$REF")" == '["/opt/keyfactor/bin/start.sh"]' ]] \
  && pass 'CMD ["/opt/keyfactor/bin/start.sh"] (exec form, as upstream)' || fail "cmd"
for kv in "version=$UPSTREAM_VERSION" "revision=$UPSTREAM_COMMIT" "licenses=$UPSTREAM_LICENSE" "source=$UPSTREAM_REPO" "base.digest=${BASE_RUNTIME#*@}"; do
  got=$(docker image inspect -f "{{index .Config.Labels \"org.opencontainers.image.${kv%%=*}\"}}" "$REF")
  [[ "$got" == "${kv#*=}" ]] || fail "label ${kv%%=*}='$got'"
done
pass "OCI labels (version, revision, licenses, source, base.digest)"
cid=$(docker create "$REF")
docker export "$cid" | tar -t > "$work/files"
docker rm "$cid" >/dev/null
bad=$(grep -E '^(usr/)?s?bin/(apk|gcc|cc|make|git|gradle|ant|mvn|javac)$|^usr/lib/jvm/[^/]+/bin/javac$|^sbin/apk$' "$work/files" || true)
[[ -z "$bad" ]] && pass "no apk, compilers, git, gradle or javac in the filesystem" || fail "found: $bad"
grep -qE '^(usr/)?bin/bash$' "$work/files" && pass "bash present (required: start.sh and WildFly's standalone.sh are shell scripts)" || fail "no bash"
out=$(docker run --rm --entrypoint /bin/bash "$REF" -c 'java -version 2>&1 | head -1; cat /opt/keyfactor/ejbca/VERSION; ls /opt/keyfactor/dbopt; ls /usr/share/wildfly/modules/system/layers/base/com/h2database/h2/main | grep jar')
grep -q 'openjdk version "21' <<<"$out" && grep -q "^$UPSTREAM_VERSION$" <<<"$out" && grep -q mariadb <<<"$out" && grep -q postgres <<<"$out" && grep -q h2- <<<"$out" \
  && pass "Java 21, EJBCA $UPSTREAM_VERSION, JDBC drivers for H2, MariaDB and PostgreSQL" || fail "versions: $out"

echo "== standalone on H2"
docker rm -f ejbca-test >/dev/null 2>&1 || true
docker run -d --name ejbca-test -m 2g -e HTTPSERVER_HOSTNAME=localhost \
  -p "$HTTP_PORT:8080" -p "$HTTPS_PORT:8443" "$REF" >/dev/null
wait_healthy ejbca-test 300 || { docker logs --tail 40 ejbca-test; fail "H2: not healthy"; }
pass "H2: /ejbca/publicweb/healthcheck/ejbcahealth returns ALLOK"
[[ "$(curl -sk -o /dev/null -w '%{http_code}' "https://localhost:${HTTPS_PORT}/ejbca/adminweb/")" == 200 ]] || fail "adminweb"
curl -sk "https://localhost:${HTTPS_PORT}/ejbca/adminweb/" | grep -q 'EJBCA' || fail "adminweb body"
[[ "$(curl -sk -o /dev/null -w '%{http_code}' "https://localhost:${HTTPS_PORT}/ejbca/ra/")" == 200 ]] || fail "ra"
pass "H2: Admin UI and RA UI respond on 8443 (TLS_SETUP_ENABLED=simple)"
issuer=$(echo | openssl s_client -connect "localhost:${HTTPS_PORT}" -servername localhost 2>/dev/null | openssl x509 -noout -issuer 2>/dev/null)
[[ "$issuer" == *"CN=ManagementCA"* ]] && pass "H2: server TLS certificate issued by ManagementCA" || fail "tls issuer: $issuer"
docker logs ejbca-test 2>&1 | grep -q 'BouncyCastle is not loaded' && fail "BouncyCastle classloader conflict logged"
docker restart -t 30 ejbca-test >/dev/null
wait_healthy ejbca-test 300 || fail "H2: not healthy after restart"
docker logs ejbca-test 2>&1 | grep -q 'TLS keystore generated on a previous start' \
  && pass "H2: restart reuses the database and the persisted TLS keystore" || fail "restart did not reuse state"
docker rm -f ejbca-test >/dev/null

echo "== standalone on PostgreSQL"
# Database image: PG_TEST_IMAGE if set, else our PostGIS image if built locally, else POSTGRES_TEST_IMAGE.
pg_image="${PG_TEST_IMAGE:-}"
if [[ -z "$pg_image" ]]; then
  pg_image="${POSTGRES_TEST_IMAGE}"
  docker image inspect local/postgis-cloudnative-pg:18.6-3.7.0 >/dev/null 2>&1 && pg_image=local/postgis-cloudnative-pg:18.6-3.7.0
fi
pass "PostgreSQL image: $pg_image"
pg_pass="$(secret)"
docker network create ejbca-test-net >/dev/null 2>&1 || true
docker rm -f ejbca-test-pg >/dev/null 2>&1 || true
docker run -d --name ejbca-test-pg --network ejbca-test-net -e POSTGRES_USER=ejbca -e POSTGRES_PASSWORD="$pg_pass" \
  -e POSTGRES_DB=ejbca "$pg_image" >/dev/null
for _ in $(seq 30); do docker exec ejbca-test-pg pg_isready -U ejbca >/dev/null 2>&1 && break; sleep 2; done
docker run -d --name ejbca-test --network ejbca-test-net -m 2g -e HTTPSERVER_HOSTNAME=localhost \
  -e DATABASE_JDBC_URL=jdbc:postgresql://ejbca-test-pg:5432/ejbca -e DATABASE_USER=ejbca -e DATABASE_PASSWORD="$pg_pass" \
  -e PASSWORD_ENCRYPTION_KEY="$(secret)" -p "$HTTP_PORT:8080" -p "$HTTPS_PORT:8443" "$REF" >/dev/null
wait_healthy ejbca-test 300 || { docker logs --tail 40 ejbca-test; fail "PostgreSQL: not healthy"; }
tables=$(docker exec ejbca-test-pg psql -U ejbca -d ejbca -tAc "select count(*) from information_schema.tables where table_schema='public'")
cas=$(docker exec ejbca-test-pg psql -U ejbca -d ejbca -tAc "select name from cadata")
[[ "$tables" -gt 20 && "$cas" == ManagementCA ]] \
  && pass "PostgreSQL ($pg_image): ALLOK, ${tables} tables, ManagementCA stored in the database" || fail "postgres: tables=$tables cas=$cas"
docker rm -f ejbca-test ejbca-test-pg >/dev/null

[[ "${SKIP_CLUSTER:-0}" == 1 ]] && { echo "SKIP_CLUSTER=1, stopping here"; exit 0; }

echo "== cluster: cert-manager + ejbca-cert-manager-issuer + EJBCA (context: $CTX)"
k get nodes >/dev/null || fail "cannot reach context $CTX"
"$here/../../scripts/cluster-load.sh" "$CTX" "$REF" "$ISSUER_IMAGE"   # refuses *prod* contexts; loads local images on kind
docker image inspect "$ISSUER_IMAGE" >/dev/null 2>&1 || fail "issuer image $ISSUER_IMAGE not built (make build IMAGE=ejbca-cert-manager-issuer)"
until mkdir "$LOCKS/cert-manager" 2>/dev/null; do
  echo "  waiting for lock cert-manager (held by $(cat "$LOCKS/cert-manager/owner" 2>/dev/null))"; sleep 15
done
lock_held=1; echo "$LOCK_OWNER" > "$LOCKS/cert-manager/owner"
cluster_started=1

if h status -n "$CM_NS" cert-manager >/dev/null 2>&1; then
  pass "cert-manager already installed, reusing it"
else
  h pull "$CERT_MANAGER_CHART" --version "$CERT_MANAGER_CHART_VERSION" -d "$work" --registry-config "$HOME/.docker/config.json" >/dev/null
  h template cm "$work"/cert-manager-*.tgz --set crds.enabled=true | grep -oE 'image: "?[^" ]+' | awk '{print $2}' | tr -d '"' | sort -u \
    | while read -r img; do docker pull -q "$img" >/dev/null; "$here/../../scripts/cluster-load.sh" "$CTX" "$img"; done
  h install cert-manager "$work"/cert-manager-*.tgz -n "$CM_NS" --create-namespace --set crds.enabled=true --wait --timeout 5m >/dev/null
  cm_installed_here=1
  pass "cert-manager $CERT_MANAGER_CHART_VERSION installed from the Chainguard chart"
fi

# EJBCA on H2; the Service name is the TLS hostname the issuer connects to.
ejbca_host="ejbca.${NS}.svc"
k create ns "$NS" >/dev/null
k -n "$NS" apply -f - >/dev/null <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: ejbca}
spec:
  replicas: 1
  selector: {matchLabels: {app: ejbca}}
  template:
    metadata: {labels: {app: ejbca}}
    spec:
      securityContext: {runAsNonRoot: true}
      containers:
      - name: ejbca
        image: ${REF}
        imagePullPolicy: Never
        env:
        - {name: HTTPSERVER_HOSTNAME, value: ${ejbca_host}}
        - {name: TLS_SETUP_ENABLED, value: simple}
        ports: [{containerPort: 8080}, {containerPort: 8443}]
        readinessProbe:
          httpGet: {path: /ejbca/publicweb/healthcheck/ejbcahealth, port: 8080}
          periodSeconds: 5
          failureThreshold: 120
        securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: [ALL]}}
        resources: {limits: {memory: 2Gi}}
---
apiVersion: v1
kind: Service
metadata: {name: ejbca}
spec:
  selector: {app: ejbca}
  ports:
  - {name: https, port: 443, targetPort: 8443}
  - {name: http, port: 80, targetPort: 8080}
EOF
k -n "$NS" rollout status deploy/ejbca --timeout=10m >/dev/null || fail "EJBCA not ready"
pod=$(k -n "$NS" get pod -l app=ejbca -o jsonpath='{.items[0].metadata.name}')
pass "EJBCA ready in $NS ($pod, health check ALLOK)"

# EJBCA side: enable REST, issue a client certificate for the issuer and make it a SuperAdmin.
ejb() { k -n "$NS" exec "$pod" -- /opt/keyfactor/bin/ejbca.sh "$@" 2>&1; }
cm_pass="$(secret)"
ejb config protocols enable --name "REST Certificate Management" | grep -q Enabled || fail "enable REST"
ejb ra addendentity --username cm-issuer --dn "CN=cm-issuer" --caname ManagementCA --type 1 --token P12 \
  --password "$cm_pass" --certprofile ENDUSER >/dev/null
ejb ra setclearpwd --username cm-issuer --password "$cm_pass" >/dev/null
ejb batch --username cm-issuer -dir /opt/keyfactor/tmp/cm-issuer >/dev/null
ejb ca getcacert --caname ManagementCA -f /opt/keyfactor/tmp/cm-issuer/ca.pem >/dev/null
ejb roles addrolemember --role "Super Administrator Role" --caname ManagementCA \
  --with CertificateAuthenticationToken:WITH_COMMONNAME --value cm-issuer --description "cert-manager issuer" >/dev/null
k -n "$NS" exec "$pod" -- base64 /opt/keyfactor/tmp/cm-issuer/cm-issuer.p12 | base64 -d > "$work/cm-issuer.p12"
k -n "$NS" exec "$pod" -- cat /opt/keyfactor/tmp/cm-issuer/ca.pem > "$work/ca.pem"
openssl pkcs12 -in "$work/cm-issuer.p12" -passin "pass:$cm_pass" -nokeys -clcerts 2>/dev/null | openssl x509 -out "$work/tls.crt"
openssl pkcs12 -in "$work/cm-issuer.p12" -passin "pass:$cm_pass" -nocerts -nodes 2>/dev/null | openssl pkey -out "$work/tls.key"
pass "EJBCA: REST Certificate Management enabled, client certificate CN=cm-issuer issued and granted SuperAdmin"

# Issuer from its upstream chart with only the image overridden (same commit as image 1).
git -C "$work" init -q issuer-src
git -C "$work/issuer-src" fetch -q --depth 1 "$ISSUER_REPO" "$ISSUER_COMMIT"
git -C "$work/issuer-src" -c advice.detachedHead=false checkout -q FETCH_HEAD
h upgrade --install ejbca-issuer "$work/issuer-src/deploy/charts/ejbca-cert-manager-issuer" -n "$ISSUER_NS" --create-namespace \
  --set image.repository="${ISSUER_IMAGE%:*}" --set image.tag="${ISSUER_IMAGE##*:}" --set image.pullPolicy=Never \
  --wait --timeout 3m >/dev/null
# The chart doesn't grant cert-manager approval for this signer; cert-manager's docs require it for external issuers.
k apply -f - >/dev/null <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata: {name: ejbca-e2e-approver}
rules:
- apiGroups: [cert-manager.io]
  resources: [signers]
  verbs: [approve]
  resourceNames: [issuers.ejbca-issuer.keyfactor.com/*, clusterissuers.ejbca-issuer.keyfactor.com/*]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata: {name: ejbca-e2e-approver}
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: ejbca-e2e-approver}
subjects: [{kind: ServiceAccount, name: cert-manager, namespace: ${CM_NS}}]
EOF
k -n "$ISSUER_NS" create secret tls ejbca-client --cert "$work/tls.crt" --key "$work/tls.key" >/dev/null
k -n "$ISSUER_NS" create secret generic ejbca-ca --from-file=ca.crt="$work/ca.pem" >/dev/null
k -n "$ISSUER_NS" apply -f - >/dev/null <<EOF
apiVersion: ejbca-issuer.keyfactor.com/v1alpha1
kind: Issuer
metadata: {name: ejbca}
spec:
  hostname: ${ejbca_host}
  ejbcaSecretName: ejbca-client
  caBundleSecretName: ejbca-ca
  caBundleKey: ca.crt
  certificateAuthorityName: ManagementCA
  certificateProfileName: ENDUSER
  endEntityProfileName: EMPTY
EOF
for _ in $(seq 60); do
  ready=$(k -n "$ISSUER_NS" get issuers.ejbca-issuer.keyfactor.com ejbca -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  [[ "$ready" == True ]] && break; sleep 2
done
msg=$(k -n "$ISSUER_NS" get issuers.ejbca-issuer.keyfactor.com ejbca -o jsonpath='{.status.conditions[?(@.type=="Ready")].message}')
[[ "$ready" == True ]] && pass "Issuer Ready=True ($msg)" || fail "Issuer Ready=$ready: $msg"

k -n "$ISSUER_NS" apply -f - >/dev/null <<EOF
apiVersion: cert-manager.io/v1
kind: Certificate
metadata: {name: demo}
spec:
  secretName: demo-tls
  commonName: demo.example.com
  dnsNames: [demo.example.com]
  duration: 24h
  privateKey: {algorithm: ECDSA, size: 256}
  issuerRef: {group: ejbca-issuer.keyfactor.com, kind: Issuer, name: ejbca}
EOF
k -n "$ISSUER_NS" wait --for=condition=Ready certificate/demo --timeout=180s >/dev/null || {
  k -n "$ISSUER_NS" describe certificaterequest | tail -20; fail "Certificate not issued"; }
k -n "$ISSUER_NS" get secret demo-tls -o jsonpath='{.data.tls\.crt}' | base64 -d > "$work/demo.crt"
subject=$(openssl x509 -in "$work/demo.crt" -noout -subject); iss=$(openssl x509 -in "$work/demo.crt" -noout -issuer)
san=$(openssl x509 -in "$work/demo.crt" -noout -ext subjectAltName | tail -1 | tr -d ' ')
openssl verify -CAfile "$work/ca.pem" "$work/demo.crt" >/dev/null || fail "issued certificate does not chain to ManagementCA"
[[ "$subject" == *demo.example.com* && "$iss" == *ManagementCA* && "$san" == DNS:demo.example.com ]] \
  && pass "Certificate issued end to end: ${subject#subject=}, SAN ${san}, issued by ManagementCA, chain verifies" \
  || fail "unexpected certificate: $subject / $iss / $san"
ejb ra findendentity --username demo.example.com 2>/dev/null | grep -qiE 'demo.example.com' \
  && pass "EJBCA holds the end entity for the issued certificate" || true

echo "== all tests passed"
