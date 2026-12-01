# syntax=docker/dockerfile:1
# CG_ORG has no default on purpose: digests are org-specific, so the build must name the org.
# check=skip=InvalidDefaultArgInFrom
#
# Keyfactor EJBCA Community Edition built from source and run on Wolfi WildFly, on Chainguard bases.
# Build with `make build IMAGE=ejbca-ce CG_ORG=<org>`; values come from versions.env.

ARG CG_ORG
# Registry host (and path) serving the Chainguard bases, e.g. an Artifactory remote.
ARG CG_REGISTRY=cgr.dev

# ---- rootfs: runtime packages from the org's APK repo, installed into an empty root ------------
# jdk:openjdk-21.0.13.0.3-dev
FROM ${CG_REGISTRY}/${CG_ORG}/jdk@sha256:eeb8cb24ea599435823f8ff0292c48c733cb308473d820d185c920a0e847d7e0 AS rootfs
USER root
ARG APK_LOCK
# No apk-tools in the result: the runtime gets a shell (start.sh and WildFly's launcher are shell
# scripts) but no package manager.
RUN apk add --root /rootfs --initdb --no-cache \
        --keys-dir /etc/apk/keys --repositories-file /etc/apk/repositories \
        $(echo "${APK_LOCK}" | tr , " ") \
 && rm -rf /rootfs/etc/apk/cache /rootfs/var/cache/apk \
# ldconfig's aux-cache records inode data and differs on every build; ld.so.cache is kept.
 && rm -f /rootfs/var/cache/ldconfig/aux-cache \
# WildFly adds resteasy-crypto to JAX-RS deployments as an optional dependency, and it drags WildFly's
# BouncyCastle into ejbca-rest-api.war ("BouncyCastle is not loaded by an EJBCA classloader").
# Upstream's trimmed WildFly doesn't ship it either.
 && rm -rf /rootfs/usr/share/wildfly/modules/system/layers/base/org/jboss/resteasy/resteasy-crypto
# UID 10001, GID 0 as upstream. Writable paths are owned 10001:0 with g=u, so arbitrary UIDs in
# group 0 (OpenShift) also work.
RUN echo 'ejbca:x:10001:0:EJBCA:/opt/keyfactor:/sbin/nologin' >> /rootfs/etc/passwd \
 && w=/rootfs/usr/share/wildfly/standalone \
 && rm -rf $w/tmp $w/data $w/log && mkdir -p $w/tmp $w/data $w/log \
 && chown -R 10001:0 $w && chmod -R g=u $w

# ---- build: EAR, EJB CLI and clientToolBox from source -------------------------------------------
# jdk:openjdk-21.0.13.0.3-dev (Java bytecode, so build on the native platform)
FROM --platform=$BUILDPLATFORM ${CG_REGISTRY}/${CG_ORG}/jdk@sha256:eeb8cb24ea599435823f8ff0292c48c733cb308473d820d185c920a0e847d7e0 AS builder
USER root
ARG APK_GRADLE
ARG UPSTREAM_REPO
ARG UPSTREAM_COMMIT
ARG UPSTREAM_VERSION
ARG SOURCE_DATE_EPOCH
RUN apk add --no-cache "${APK_GRADLE}" git

WORKDIR /src
RUN git init -q . \
 && git remote add origin "${UPSTREAM_REPO}" \
 && git fetch -q --depth 1 origin "${UPSTREAM_COMMIT}" \
 && git -c advice.detachedHead=false checkout -q FETCH_HEAD \
 && test "$(git rev-parse HEAD)" = "${UPSTREAM_COMMIT}"

# The CLI build links against WildFly's jboss-client.jar. WildFly is copied in rather than
# installed, because its JRE dependency would replace this JDK's module image.
COPY --from=rootfs /rootfs/usr/share/wildfly /opt/wildfly
COPY conf/ /src/conf/
COPY build/reproducible.init.gradle /root/.gradle/init.d/reproducible.gradle
# Version string as upstream's release sets it ("EJBCA 9.6.3 Community (<revision>)"); the source
# tree defaults to "Enterprise (working copy)".
RUN sed -i -e 's/^app.edition.verbose=.*/app.edition.verbose=Community/' \
           -e "s/^git.revision=.*/git.revision=${UPSTREAM_COMMIT}/" src/internal.properties
# All of EJBCA's dependencies are vendored in lib/ (flatDir repositories), so Gradle fetches nothing.
RUN --mount=type=cache,target=/root/.gradle/caches \
    APPSRV_HOME=/opt/wildfly gradle --no-daemon --offline --console=plain -q -Pedition=ce \
        ear :modules:ejbca-ejb-cli:build :modules:clientToolBox:assemble -x test

# Lay out /opt/keyfactor as upstream does.
ARG MARIADB_JDBC_VERSION
ARG MARIADB_JDBC_SHA256
ARG POSTGRES_JDBC_VERSION
ARG POSTGRES_JDBC_SHA256
# Optional Maven mirror (e.g. an Artifactory Maven remote); the checksums are unchanged.
ARG MAVEN_MIRROR
ADD --checksum=sha256:${MARIADB_JDBC_SHA256} \
    ${MAVEN_MIRROR:-https://repo1.maven.org/maven2}/org/mariadb/jdbc/mariadb-java-client/${MARIADB_JDBC_VERSION}/mariadb-java-client-${MARIADB_JDBC_VERSION}.jar \
    /tmp/jdbc/mariadb.jar
ADD --checksum=sha256:${POSTGRES_JDBC_SHA256} \
    ${MAVEN_MIRROR:-https://repo1.maven.org/maven2}/org/postgresql/postgresql/${POSTGRES_JDBC_VERSION}/postgresql-${POSTGRES_JDBC_VERSION}.jar \
    /tmp/jdbc/postgres.jar
RUN set -e; k=/out/opt/keyfactor; e=$k/ejbca \
 && install -D -m 0644 /tmp/jdbc/mariadb.jar $k/dbopt/mariadb/jdbc-driver.jar \
 && install -D -m 0644 /tmp/jdbc/postgres.jar $k/dbopt/postgres/jdbc-driver.jar \
 && mkdir -p $e/dist/ejbca.ear $e/bin $e/plugins $k/bin $k/tmp $k/secrets /out/mnt/persistent /out/etc/ejbca \
 && cd $e/dist/ejbca.ear && jar -xf /src/build/libs/ejbca.ear && cd / \
 && cp -a /src/dist/ejbca-ejb-cli /src/dist/clientToolBox $e/dist/ \
 && cp /src/bin/ejbca.sh /src/bin/log4j-cli.properties $e/bin/ \
 && cp -a /src/conf $e/conf && rm -f $e/conf/*.sample $e/conf/jndi.properties.jboss7 && rm -rf $e/conf/plugins $e/conf/logdevices \
 && printf '%s\n' "${UPSTREAM_VERSION}" > $e/VERSION \
 && cp /src/LICENSE $e/LICENSE \
 && ln -s /opt/keyfactor/ejbca/bin/ejbca.sh $k/bin/ejbca.sh \
 && ln -s /opt/keyfactor/ejbca/dist/clientToolBox/ejbcaClientToolBox.sh $k/bin/ejbcaClientToolBox.sh \
 && ln -s /usr/share/wildfly $k/appserver \
 && ln -s /usr/share/wildfly $k/wildfly-39.0.1.Final \
 && ln -s /mnt/external/secrets $k/secrets/external \
 && ln -s /mnt/persistent/secrets $k/secrets/persistent \
 && ln -s /opt/keyfactor/ejbca/conf /out/etc/ejbca/conf

# WildFly configuration: JDBC driver modules, then the offline CLI edits to standalone.xml.
COPY wildfly/modules/ /opt/wildfly/modules/
COPY wildfly/configure.cli /tmp/configure.cli
RUN ln -s /out/opt/keyfactor/dbopt/mariadb/jdbc-driver.jar /opt/wildfly/modules/org/mariadb/jdbc/main/jdbc-driver.jar \
 && ln -s /out/opt/keyfactor/dbopt/postgres/jdbc-driver.jar /opt/wildfly/modules/org/postgresql/main/jdbc-driver.jar \
 && JAVA_OPTS="-Xmx256m" /opt/wildfly/bin/jboss-cli.sh --file=/tmp/configure.cli \
 && mkdir -p /out/usr/share/wildfly/standalone/configuration /out/usr/share/wildfly/modules/org/mariadb/jdbc/main /out/usr/share/wildfly/modules/org/postgresql/main \
 && cp /opt/wildfly/standalone/configuration/standalone.xml /out/usr/share/wildfly/standalone/configuration/standalone.xml.original \
 && cp /opt/wildfly/modules/org/mariadb/jdbc/main/module.xml /out/usr/share/wildfly/modules/org/mariadb/jdbc/main/ \
 && cp /opt/wildfly/modules/org/postgresql/main/module.xml /out/usr/share/wildfly/modules/org/postgresql/main/ \
 && ln -s /opt/keyfactor/dbopt/mariadb/jdbc-driver.jar /out/usr/share/wildfly/modules/org/mariadb/jdbc/main/jdbc-driver.jar \
 && ln -s /opt/keyfactor/dbopt/postgres/jdbc-driver.jar /out/usr/share/wildfly/modules/org/postgresql/main/jdbc-driver.jar \
 && mkdir -p /out/mnt/persistent/secrets \
 && for d in /out/usr/share/wildfly/standalone /out/opt/keyfactor/tmp /out/opt/keyfactor/ejbca/conf \
             /out/opt/keyfactor/ejbca/dist/ejbca.ear/lib /out/mnt/persistent /out/etc/ejbca; do \
      chown -R 10001:0 $d && chmod -R g=u $d; done

# ---- runtime ----------------------------------------------------------------------------------------
# static:latest (static publishes no versioned tags, so the digest is the pin)
FROM ${CG_REGISTRY}/${CG_ORG}/static@sha256:0e1f59d87679ec544314c8cb7b8816271534ae1fe814539b172917dc0c0e94ae

ARG UPSTREAM_REPO
ARG UPSTREAM_VERSION
ARG UPSTREAM_COMMIT
ARG UPSTREAM_LICENSE
ARG BASE_NAME
ARG BASE_DIGEST

COPY --from=rootfs /rootfs/ /
COPY --from=builder /out/ /
COPY --chmod=0755 bin/ /opt/keyfactor/bin/

LABEL org.opencontainers.image.title="ejbca-ce" \
      org.opencontainers.image.description="Keyfactor EJBCA Community Edition built from source on Chainguard bases. Not intended for production use." \
      org.opencontainers.image.source="${UPSTREAM_REPO}" \
      org.opencontainers.image.version="${UPSTREAM_VERSION}" \
      org.opencontainers.image.revision="${UPSTREAM_COMMIT}" \
      org.opencontainers.image.licenses="${UPSTREAM_LICENSE}" \
      org.opencontainers.image.base.name="${BASE_NAME}" \
      org.opencontainers.image.base.digest="${BASE_DIGEST}"

# Same env vars and defaults as keyfactor/ejbca-ce 9.6.3.
ENV JAVA_HOME=/usr/lib/jvm/default-jvm \
    JBOSS_HOME=/usr/share/wildfly \
    EJBCA_HOME=/opt/keyfactor/ejbca \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/opt/keyfactor/bin:/opt/keyfactor/appserver/bin \
    LOG_LEVEL_APP=INFO \
    LOG_LEVEL_SERVER=INFO \
    LOG_LEVEL_SERVER_SUBSYSTEMS=WARN \
    LOG_STORAGE_LOCATION= \
    LOG_STORAGE_MAX_SIZE_MB=256 \
    PROXY_AJP_BIND= \
    PROXY_HTTP_BIND= \
    LOG_AUDIT_TO_DB=false \
    APPSERVER_DEPLOYMENT_TIMEOUT=300 \
    APPSERVER_USE_MANAGED_ID=false \
    HTTPSERVER_HOSTNAME= \
    ALLOWED_HOSTNAMES= \
    SMTP_DESTINATION=localhost \
    SMTP_DESTINATION_PORT=25 \
    SMTP_FROM= \
    SMTP_TLS_ENABLED=true \
    SMTP_SSL_ENABLED=true \
    SMTP_USERNAME=mail-client \
    SMTP_PASSWORD=gotmail \
    ADMINWEB_ACCESS=true \
    OBSERVABLE_BIND=127.0.0.1 \
    METRICS_ENABLED=false \
    DATABASE_MAX_POOL_SIZE=150 \
    EJB_THREAD_POOL_COUNT=100 \
    MAX_CONNECTIONS=2000 \
    NO_REQUEST_TIMEOUT=5000 \
    HIGH_AVAILABILITY= \
    JGROUPS_K8S_NAMESPACE= \
    JGROUPS_K8S_LABEL= \
    JGROUPS_KEYSTORE_SECRET=changeit \
    DATABASE_JDBC_URL="jdbc:h2:/mnt/persistent/ejbcadb;DB_CLOSE_DELAY=-1;NON_KEYWORDS=VALUE" \
    DATABASE_USER=ejbca \
    DATABASE_PASSWORD=ejbca \
    ENABLE_DATABASE_SCHEMA_N_CONN_TEST=true \
    TLS_SETUP_ENABLED=simple \
    LOG_LEVEL_APP_WS_TRANSACTIONS=DEBUG \
    ENABLE_FEATURE_EIDAS=false \
    PASSWORD_ENCRYPTION_KEY= \
    EJBCA_CLI_DEFAULTPASSWORD= \
    EJBCA_CLI_DEFAULT_USERNAME= \
    EJBCA_CLI_DEFAULT_PASSWORD= \
    OCSP_CHECK_SIGN_CERT_VALIDITY=true \
    EJBCA_RNGALGORITHM=

USER 10001
WORKDIR /opt/keyfactor
VOLUME /mnt/persistent
EXPOSE 8080 8443 8009 8081 8082 7600 57600
CMD ["/opt/keyfactor/bin/start.sh"]
