#!/usr/bin/env bash
# Smoke and functional tests for local/activemq-artemis-broker-kubernetes.
#
#   1. image checks: user, cmd, labels, ports, env, /bin/sh is bash, no package manager or build tools
#   2. layout parity with the upstream image: paths, owners, modes, symlinks and script contents
#   3. standalone broker: producer/consumer, Jolokia via the console, readinessProbe.sh
#   4. arbitrary UID (OpenShift style, gid 0) with the Jolokia JVM agent and the metrics plugin
#
# The cluster flow with the operator and init image lives in images/activemq-artemis-broker-init/test.sh.
# Set SKIP_PARITY=1 to skip step 2 (it exports both images, about 1 GB).
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=versions.env
: "${CG_REGISTRY:=cgr.dev}"
source "$here/versions.env"
REF="${LOCAL_REF:-local/activemq-artemis-broker-kubernetes:${UPSTREAM_VERSION}}"
UP="${UPSTREAM_IMAGE}"
P_CONSOLE=18301 P_AGENT=18302 P_CONSOLE2=18303

pass() { printf '  \033[32mPASS\033[0m %s\n' "$*"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$*"; exit 1; }
# Reads the whole log (grep -q would SIGPIPE docker logs under pipefail).
has_log() { docker logs "$1" 2>&1 | grep -c -- "$2" >/dev/null; }

work="$(mktemp -d)"
cleanup() { docker rm -f broker-test broker-test-uid >/dev/null 2>&1 || true; rm -rf "$work"; }
trap cleanup EXIT

inspect() { docker image inspect -f "$1" "$REF"; }

echo "== image checks: $REF"
docker image inspect "$REF" >/dev/null 2>&1 || fail "image $REF not found; run make build first"

[[ "$(inspect '{{.Config.User}}')" == "185:0" ]] && pass "USER 185:0 (upstream contract)" || fail "user $(inspect '{{.Config.User}}')"
[[ "$(inspect '{{json .Config.Cmd}}')" == '["/opt/amq/bin/launch.sh","start"]' ]] \
  && pass "CMD [\"/opt/amq/bin/launch.sh\",\"start\"] (exec form)" || fail "cmd $(inspect '{{json .Config.Cmd}}')"
[[ "$(inspect '{{.Config.WorkingDir}}')" == "/home/jboss" ]] && pass "WORKDIR /home/jboss" || fail "workdir"

for kv in "version=$UPSTREAM_VERSION" "revision=$UPSTREAM_COMMIT" "licenses=$UPSTREAM_LICENSE" "source=$UPSTREAM_REPO" \
          "base.digest=${BASE_RUNTIME#*@}"; do
  got=$(inspect "{{index .Config.Labels \"org.opencontainers.image.${kv%%=*}\"}}")
  [[ "$got" == "${kv#*=}" ]] || fail "label ${kv%%=*}='$got'"
done
pass "OCI labels (version, revision, licenses, source, base.digest)"

ports=$(inspect '{{range $p, $_ := .Config.ExposedPorts}}{{$p}} {{end}}' | tr ' ' '\n' | sed 's#/tcp##' | grep . | sort -n | tr '\n' ' ')
want="1883 5445 5671 5672 7800 8080 8161 8443 8778 8888 9876 61612 61613 61616 61617 "
[[ "$ports" == "$want" ]] && pass "EXPOSE matches upstream ($ports)" || fail "ports '$ports'"

env=$(inspect '{{range .Config.Env}}{{.}}{{"\n"}}{{end}}')
for e in AMQ_HOME=/opt/amq AMQ_NAME=broker AMQ_ROLE=admin AMQ_CLUSTERED=false AMQ_RESET_CONFIG=false \
         APACHE_ARTEMIS_VERSION=$ARTEMIS_VERSION HOME=/home/jboss JBOSS_CONTAINER_JOLOKIA_MODULE=/opt/jboss/container/jolokia; do
  grep -qxF "$e" <<<"$env" || fail "env $e missing"
done
pass "upstream env vars present (AMQ_*, HOME, JBOSS_CONTAINER_*)"

cid=$(docker create "$REF")
docker export "$cid" > "$work/ours.tar"
docker rm "$cid" >/dev/null
if tar -tf "$work/ours.tar" | grep -cE '^(s?bin|usr/s?bin)/(apk|git|wget|gcc|cc|make|mvn)$' >/dev/null; then
  fail "package manager or build tool present: $(tar -tf "$work/ours.tar" | grep -E '^(s?bin|usr/s?bin)/(apk|git|wget|gcc|cc|make|mvn)$' | tr '\n' ' ')"
fi
pass "no apk, git, wget, compilers or maven"
out=$(docker run --rm --entrypoint /bin/bash "$REF" -c 'readlink -f /bin/sh; java -version 2>&1 | head -1; /opt/amq/bin/artemis version | grep -m1 "Apache Artemis"')
grep -q '^/usr/bin/bash$' <<<"$out" && pass "/bin/sh is bash (upstream scripts need bash syntax)" || fail "/bin/sh: $out"
grep -q 'version "21' <<<"$out" && pass "Java: $(sed -n 2p <<<"$out")" || fail "java: $out"
grep -q "Apache Artemis $ARTEMIS_VERSION" <<<"$out" && pass "artemis version: $(sed -n 3p <<<"$out")" || fail "artemis: $out"

if [[ "${SKIP_PARITY:-0}" != 1 ]]; then
  echo "== layout parity with $UP"
  docker pull -q "$UP" >/dev/null
  cid=$(docker create "$UP")
  docker export "$cid" > "$work/up.tar"
  docker rm "$cid" >/dev/null
  # Paths the CEKit modules create. Excluded: UBI/Maven S2I tooling and dotfiles from the base,
  # and the osx/windows netty-tcnative jars (see README).
  listing() {
    tar -tvf "$1" | awk '{p=$9; for(i=10;i<=NF;i++)p=p" "$i; print p"\t"$1"\t"$3":"$4}' \
      | sed -E 's#^([^\t]*)/\t#\1\t#' \
      | grep -E '^(opt|usr/local/s2i|home/jboss|deployments)(/|\t)' \
      | grep -vE '^opt/jboss/container/(java|maven|openjdk)|^home/jboss/\.|^usr/local/s2i/(save-artifacts|usage)|netty-tcnative-boringssl-static-.*-(osx|windows)-' \
      | sort
  }
  listing "$work/up.tar" > "$work/up.l"; listing "$work/ours.tar" > "$work/ours.l"
  diff <(cut -f1 "$work/up.l") <(cut -f1 "$work/ours.l") > "$work/paths.diff" || fail "path differences: $(head -20 "$work/paths.diff")"
  diff "$work/up.l" "$work/ours.l" > "$work/meta.diff" || fail "mode/owner differences: $(head -20 "$work/meta.diff")"
  pass "$(wc -l < "$work/ours.l" | tr -d ' ') paths match upstream (type, mode, owner, symlink target)"
  n=0
  while IFS=$'\t' read -r f mode _; do
    [[ "$mode" == -* ]] || continue
    a=$(tar -xOf "$work/up.tar" "$f" | shasum -a 256 | cut -d' ' -f1)
    b=$(tar -xOf "$work/ours.tar" "$f" | shasum -a 256 | cut -d' ' -f1)
    [[ "$a" == "$b" ]] || fail "content differs: $f"
    n=$((n + 1))
  done < "$work/ours.l"
  pass "$n files byte-identical (Artemis distribution, scripts, agents, jars)"
fi

echo "== standalone broker"
docker run -d --name broker-test -e AMQ_USER=admin -e AMQ_PASSWORD=admin -p "$P_CONSOLE:8161" "$REF" >/dev/null
for _ in $(seq 240); do has_log broker-test AMQ241004 && break; sleep 1; done
has_log broker-test 'AMQ221007: Server is now active' && pass "broker active" || fail "broker did not start: $(docker logs broker-test 2>&1 | tail -20)"
msgs=$(docker exec broker-test bash -c 'A=/home/jboss/broker/bin/artemis; U="--user admin --password admin --url tcp://$(hostname -f):61616";
  $A producer $U --destination queue://CATSMOKE --message-count 100 2>&1 | grep -o "Produced: [0-9]* messages";
  $A consumer $U --destination queue://CATSMOKE --message-count 100 2>&1 | grep -o "Consumed: [0-9]* messages" | tail -1')
grep -q 'Produced: 100' <<<"$msgs" && grep -q 'Consumed: 100' <<<"$msgs" && pass "artemis producer/consumer: 100 messages each way" || fail "messaging: $msgs"
ver=$(curl -fsS -u admin:admin -H 'Origin: http://localhost' \
  "http://localhost:$P_CONSOLE/console/jolokia/read/org.apache.activemq.artemis:broker=%22broker%22/Version" | jq -r .value)
[[ "$ver" == "$ARTEMIS_VERSION" ]] && pass "Jolokia (console) reports broker version $ver" || fail "jolokia: '$ver'"
docker exec broker-test bash /opt/amq/bin/readinessProbe.sh >/dev/null && pass "readinessProbe.sh exits 0" || fail "readinessProbe.sh"
docker rm -f broker-test >/dev/null

echo "== arbitrary UID, Jolokia JVM agent, metrics plugin"
docker run -d --name broker-test-uid --user 1000680000:0 -e AMQ_USER=admin -e AMQ_PASSWORD=admin \
  -e AMQ_ENABLE_JOLOKIA_AGENT=true -e AMQ_JOLOKIA_AGENT_USER=jol -e AMQ_JOLOKIA_AGENT_PASSWORD=jolpw \
  -e AMQ_ENABLE_METRICS_PLUGIN=true -p "$P_AGENT:8778" -p "$P_CONSOLE2:8161" "$REF" >/dev/null
for _ in $(seq 240); do has_log broker-test-uid AMQ241004 && break; sleep 1; done
has_log broker-test-uid 'AMQ221007' && pass "broker active as uid 1000680000 gid 0" || fail "arbitrary uid: $(docker logs broker-test-uid 2>&1 | tail -20)"
agent=$(curl -ksS -u jol:jolpw "https://localhost:$P_AGENT/jolokia/version" | jq -r .status)
[[ "$agent" == 200 ]] && pass "Jolokia JVM agent on 8778 (https, basic auth)" || fail "jolokia agent status '$agent'"
m=$(curl -fsS -u admin:admin "http://localhost:$P_CONSOLE2/metrics/" | grep -c '^artemis_' || true)
[[ "$m" -gt 0 ]] && pass "Prometheus metrics plugin: $m artemis_* series" || fail "no metrics"

echo "== all tests passed"
