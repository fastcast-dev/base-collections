# syntax=docker/dockerfile:1
# CG_ORG has no default on purpose: digests are org-specific, so the build must name the org.
# check=skip=InvalidDefaultArgInFrom
#
# arkmq-org broker-kubernetes image (Apache Artemis) on Chainguard bases. The upstream CEKit
# modules (broker-image, broker-kubernetes-image, cct_module) are flattened into the steps below.
# Build with `make build IMAGE=activemq-artemis-broker-kubernetes CG_ORG=<org>`.

ARG CG_ORG
# Registry host (and path) serving the Chainguard bases, e.g. an Artifactory remote.
ARG CG_REGISTRY=cgr.dev

# ---- fetch and assemble /rootfs --------------------------------------------
# chainguard-base:latest (publishes no versioned tags, so the digest is the pin)
FROM ${CG_REGISTRY}/${CG_ORG}/chainguard-base@sha256:12a946d39963ed9d60116204f5f4fc681acaa57785e8c5b076ec77c541d1234a AS fetch

ARG UPSTREAM_REPO
ARG UPSTREAM_COMMIT
ARG CCT_MODULE_REPO
ARG CCT_MODULE_COMMIT
ARG ARTEMIS_VERSION
ARG ARTEMIS_URL
ARG ARTEMIS_SHA512
ARG ARTEMIS_KEYS_URL
ARG ARTEMIS_GPG_FINGERPRINT
# Optional mirrors for the artifacts.lock downloads (e.g. Artifactory Maven and generic remotes).
# URLs in artifacts.lock stay canonical; matching prefixes are rewritten, and sha256 is still checked.
# An optional netrc secret authenticates curl: --secret id=netrc,src=$HOME/.netrc
ARG MAVEN_MIRROR
ARG GITHUB_MIRROR

RUN apk add --no-cache curl git gpg unzip

# Upstream module sources, fetched by commit; the build fails if HEAD is anything else.
RUN set -eu; \
    for spec in "k8s ${UPSTREAM_REPO} ${UPSTREAM_COMMIT}" "cct ${CCT_MODULE_REPO} ${CCT_MODULE_COMMIT}"; do \
      set -- $spec; \
      git init -q "/src/$1"; \
      git -C "/src/$1" fetch -q --depth 1 "$2" "$3"; \
      git -C "/src/$1" -c advice.detachedHead=false checkout -q FETCH_HEAD; \
      test "$(git -C "/src/$1" rev-parse HEAD)" = "$3"; \
    done

# Apache Artemis: check SHA-512 and that the signature comes from the pinned release key.
RUN --mount=type=secret,id=netrc,target=/root/.netrc \
    set -eu; cd /tmp; \
    curl -fsSL --netrc-optional -o artemis.zip "${ARTEMIS_URL}"; \
    curl -fsSL --netrc-optional -o artemis.zip.asc "${ARTEMIS_URL}.asc"; \
    curl -fsSL --netrc-optional -o KEYS "${ARTEMIS_KEYS_URL}"; \
    echo "${ARTEMIS_SHA512}  artemis.zip" | sha512sum -c -; \
    export GNUPGHOME="$(mktemp -d)"; \
    # KEYS holds some legacy keys gpg rejects (exit 2); the fingerprint check below is the gate.
    gpg --batch -q --import KEYS 2>/dev/null || true; \
    gpg --batch --status-fd 1 --verify artemis.zip.asc artemis.zip 2>/dev/null \
      | grep -q "^\[GNUPG:\] VALIDSIG ${ARTEMIS_GPG_FINGERPRINT} "; \
    mkdir -p /rootfs/opt; \
    unzip -q artemis.zip -d /tmp/dist; \
    mv "/tmp/dist/apache-artemis-${ARTEMIS_VERSION}" /rootfs/opt/amq

# Agents, the metrics plugin, Keycloak adapter jars and netty-tcnative (sha256-pinned).
RUN --mount=type=bind,source=artifacts.lock,target=/tmp/artifacts.lock \
    --mount=type=secret,id=netrc,target=/root/.netrc \
    set -eu; \
    grep -vE '^(#|$)' /tmp/artifacts.lock | while read -r dest sha url; do \
      case "$url" in \
        https://repo.maven.apache.org/maven2/*|https://repo1.maven.org/maven2/*) \
          [ -z "${MAVEN_MIRROR:-}" ] || url="${MAVEN_MIRROR}/${url#https://*/maven2/}" ;; \
        https://github.com/*) \
          [ -z "${GITHUB_MIRROR:-}" ] || url="${GITHUB_MIRROR}/${url#https://github.com/}" ;; \
      esac; \
      mkdir -p "/rootfs/$(dirname "$dest")"; \
      curl -fsSL --netrc-optional -o "/rootfs/$dest" "$url"; \
      echo "$sha  /rootfs/$dest" | sha256sum -c - >/dev/null; \
    done

# Flattened module steps. Files, links, owners and modes match the upstream image.
RUN set -eu; \
    K=/src/k8s/modules; C=/src/cct; R=/rootfs; A=$R/opt/amq; \
    # apache.artemis.launch, .custom.config, .jolokia.access, .s2i
    install -m 0755 $K/apache-artemis-launch/added/launch.sh               $A/bin/launch.sh; \
    install -m 0755 $K/apache-artemis-launch/added/readinessProbe.sh       $A/bin/readinessProbe.sh; \
    install -m 0755 $K/apache-artemis-launch/added/drain.sh                $A/bin/drain.sh; \
    install -m 0755 $K/apache-artemis-custom-config/added/configure_custom_config.sh $A/bin/; \
    install -m 0755 $K/apache-artemis-jolokia-access/added/configure_jolokia_access.sh $A/bin/; \
    install -m 0755 $K/apache-artemis-s2i/added/configure_s2i_files.sh     $A/bin/; \
    mkdir -p $A/conf; \
    install -m 0664 $K/apache-artemis-launch/added/jgroups-ping.xml        $A/conf/; \
    install -m 0664 $K/apache-artemis-launch/added/log4j2.properties       $A/conf/; \
    # jboss.container.util.logging.bash
    install -D -m 0774 $C/jboss/container/util/logging/bash/artifacts/opt/jboss/container/util/logging/logging.sh \
      $R/opt/jboss/container/util/logging/logging.sh; \
    mkdir -p $A/bin/launch; \
    ln -s /opt/jboss/container/util/logging/logging.sh $A/bin/launch/logging.sh; \
    # jboss.container.s2i.core.bash, jboss.container.amq.s2i.bash (os-amq-s2i's own assemble is
    # overwritten by this module's in the upstream image, so this copy is the one shipped)
    install -D -m 0774 $C/jboss/container/s2i/core/bash/artifacts/opt/jboss/container/s2i/core/s2i-core \
      $R/opt/jboss/container/s2i/core/s2i-core; \
    install -D -m 0774 $C/jboss/container/amq/s2i/bash/artifacts/opt/jboss/container/amq/s2i/s2i-core-hooks \
      $R/opt/jboss/container/amq/s2i/s2i-core-hooks; \
    install -D -m 0775 $C/jboss/container/amq/s2i/bash/artifacts/usr/local/s2i/run $R/usr/local/s2i/run; \
    install -D -m 0774 $C/jboss/container/amq/s2i/bash/artifacts/usr/local/s2i/assemble $R/usr/local/s2i/assemble; \
    mkdir -p $R/deployments/data; \
    # jboss.container.jolokia.bash (legacy 1.7.2 agent used by AMQ_ENABLE_JOLOKIA_AGENT)
    install -D -m 0774 $C/jboss/container/jolokia/bash/artifacts/opt/jboss/container/jolokia/jolokia-opts \
      $R/opt/jboss/container/jolokia/jolokia-opts; \
    chmod 0774 $R/opt/jboss/container/jolokia/jolokia-jvm-1.7.2-agent.jar; \
    mkdir -p $R/opt/jboss/container/jolokia/etc; \
    ln -s /opt/jboss/container/jolokia/jolokia-jvm-1.7.2-agent.jar $R/opt/jboss/container/jolokia/jolokia.jar; \
    ln -s /opt/jboss/container/jolokia $R/opt/jolokia; \
    ln -s /opt/agents/jolokia.jar $R/opt/jboss/container/jolokia/javaagent.jar; \
    # jboss.container.user: home directory
    mkdir -p $R/home/jboss; \
    # apache.artemis.chown, os-amq-permissions: jboss (185) and group root, group-writable
    chmod 0755 $A $A/bin; \
    chown -R 185:0 $A $R/opt/jboss $R/usr/local/s2i $R/deployments $R/home/jboss; \
    chown -h 185:0 $R/opt/jolokia; \
    chown 185:0 $R/opt $R/usr/local; \
    chmod -R g+rwX $A $R/deployments; \
    find $R/opt/jboss $R/usr/local/s2i -type d -exec chmod 0775 {} +; \
    chmod 0775 $R/opt $R/usr/local; \
    chmod 0770 $R/home/jboss; \
    # files upstream copies in as root after the permissions module
    chown 0:0 $A/bin/readinessProbe.sh $A/bin/drain.sh $A/bin/configure_custom_config.sh \
      $A/bin/configure_jolokia_access.sh $A/bin/configure_s2i_files.sh; \
    chown -h 0:0 $R/opt/jboss/container/jolokia/javaagent.jar; \
    chmod 0755 $A/bin/readinessProbe.sh $A/bin/drain.sh $A/bin/configure_custom_config.sh \
      $A/bin/configure_jolokia_access.sh $A/bin/configure_s2i_files.sh $A/bin/launch.sh

# Downloaded artefacts are root-owned 0644 upstream, apart from the legacy Jolokia agent.
RUN --mount=type=bind,source=artifacts.lock,target=/tmp/artifacts.lock \
    set -eu; \
    grep -vE '^(#|$)' /tmp/artifacts.lock | while read -r dest sha url; do \
      case "$dest" in opt/jboss/*) continue ;; esac; \
      chown 0:0 "/rootfs/$dest"; chmod 0644 "/rootfs/$dest"; \
    done; \
    chown 0:0 /rootfs/opt/agents; chmod 0755 /rootfs/opt/agents

# ---- runtime --------------------------------------------------------------
# chainguard-base:latest. A shell is required at runtime: launch.sh, readinessProbe.sh and
# drain.sh are bash scripts, and the operator runs its commands through /bin/bash.
FROM ${CG_REGISTRY}/${CG_ORG}/chainguard-base@sha256:12a946d39963ed9d60116204f5f4fc681acaa57785e8c5b076ec77c541d1234a

ARG UPSTREAM_REPO
ARG UPSTREAM_VERSION
ARG UPSTREAM_COMMIT
ARG UPSTREAM_LICENSE
ARG ARTEMIS_VERSION
ARG BASE_NAME
ARG BASE_DIGEST

# Wolfi packages at pinned versions (packages.lock). /bin/sh becomes bash (bash-binsh), as on
# UBI, because upstream's "#!/bin/sh" scripts use bash syntax. jboss is 185 with primary group
# root, and /etc/passwd is group-writable for arbitrary UIDs, as upstream. apk itself is removed,
# as is the ldconfig aux-cache (it records inode times and breaks reproducibility).
RUN --mount=type=bind,source=packages.lock,target=/tmp/packages.lock \
    apk add --no-cache $(grep -vE '^(#|$)' /tmp/packages.lock) \
 && echo 'jboss:x:185:0:JBoss user:/home/jboss:/sbin/nologin' >> /etc/passwd \
 && echo 'jboss:x:185:jboss' >> /etc/group \
 && chmod 0664 /etc/passwd \
 && apk del --no-cache wolfi-base apk-tools wolfi-keys >/dev/null \
 && rm -rf /var/cache/apk /etc/apk/keys /var/cache/ldconfig/aux-cache

COPY --from=fetch /rootfs/ /

LABEL org.opencontainers.image.title="activemq-artemis-broker-kubernetes" \
      org.opencontainers.image.description="ArkMQ broker-kubernetes (Apache Artemis ${ARTEMIS_VERSION}) rebuilt on Chainguard" \
      org.opencontainers.image.source="${UPSTREAM_REPO}" \
      org.opencontainers.image.version="${UPSTREAM_VERSION}" \
      org.opencontainers.image.revision="${UPSTREAM_COMMIT}" \
      org.opencontainers.image.licenses="${UPSTREAM_LICENSE}" \
      org.opencontainers.image.base.name="${BASE_NAME}" \
      org.opencontainers.image.base.digest="${BASE_DIGEST}" \
      io.k8s.display-name="ArkMQ Broker" \
      io.k8s.description="A reliable messaging platform that supports standard messaging paradigms for a real-time enterprise." \
      io.openshift.tags="messaging,artemis,java,xpaas" \
      io.openshift.s2i.scripts-url="image:///usr/local/s2i"

# Same values as upstream, except JAVA_HOME/JAVA_VERSION (Wolfi JRE 21) and the UBI/Maven-only
# variables, which are dropped.
ENV container=oci \
    JAVA_HOME=/usr/lib/jvm/default-jvm \
    JAVA_VENDOR=openjdk \
    JAVA_VERSION=21 \
    JAVA_DATA_DIR=/deployments/data \
    LANG=C.UTF-8 \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/s2i \
    APACHE_ARTEMIS_VERSION=${ARTEMIS_VERSION} \
    AMQ_CLUSTER_PASSWORD=cluster_password \
    AMQ_CLUSTER_USER=cluster_user \
    AMQ_CLUSTERED=false \
    AMQ_HOME=/opt/amq \
    AMQ_NAME=broker \
    AMQ_RESET_CONFIG=false \
    AMQ_ROLE=admin \
    S2I_SOURCE_DEPLOYMENTS_FILTER=* \
    JBOSS_CONTAINER_S2I_CORE_MODULE=/opt/jboss/container/s2i/core/ \
    JBOSS_CONTAINER_UTIL_LOGGING_MODULE=/opt/jboss/container/util/logging/ \
    JBOSS_CONTAINER_AMQ_S2I_MODULE=/opt/jboss/container/amq/s2i \
    HOME=/home/jboss \
    AB_JOLOKIA_AUTH_OPENSHIFT=true \
    AB_JOLOKIA_HTTPS=true \
    AB_JOLOKIA_PASSWORD_RANDOM=true \
    JBOSS_CONTAINER_JOLOKIA_MODULE=/opt/jboss/container/jolokia \
    JOLOKIA_VERSION=1.7.2

EXPOSE 1883 5445 5671 5672 61612 61613 61616 61617 7800 8080 8161 8443 8778 8888 9876

USER 185:0
WORKDIR /home/jboss
CMD ["/opt/amq/bin/launch.sh", "start"]
