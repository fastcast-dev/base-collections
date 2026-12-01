#!/bin/bash
# EJBCA CE container startup for the Chainguard-based image.
#
# Keyfactor's own container scripts are not published as source, so this is a reimplementation of
# the keyfactor/ejbca-ce 9.x env-var contract: same variable names, defaults, paths and ports.
# Supported and unsupported variables are listed in README.md.
# Some globals here are only used by the sourced functions.sh.
# shellcheck disable=SC2034
[[ -n "${DEBUG:-}" ]] && set -x
exec 2>&1

baseDir=/opt/keyfactor
appserver="$(realpath "$baseDir/appserver")"
confDir="$baseDir/ejbca/conf"
deployDir="$appserver/standalone/deployments"
mkdir -p "$baseDir/tmp"
tempDir="$(mktemp -d "$baseDir/tmp/start.XXXXXX")"
enrollmentInfo=""

# shellcheck source=internal/functions.sh
source "$baseDir/bin/internal/functions.sh"

# ---- environment ----------------------------------------------------------------------------------

for f in "$baseDir"/secrets/external/vault/*.env; do
    [[ -f "$f" ]] || continue
    log INFO "Sourcing external secrets from $(realpath "$f")."
    # shellcheck disable=SC1090
    source "$f"
done

export HTTPSERVER_HOSTNAME="${HTTPSERVER_HOSTNAME:-$(hostname -f 2>/dev/null || hostname)}"
export DATABASE_JDBC_URL="${DATABASE_JDBC_URL:-jdbc:h2:/mnt/persistent/ejbcadb;DB_CLOSE_DELAY=-1;NON_KEYWORDS=VALUE}"
export DATABASE_USER="${DATABASE_USER:-ejbca}"
export DATABASE_PASSWORD="${DATABASE_PASSWORD:-ejbca}"
export TLS_SETUP_ENABLED="${TLS_SETUP_ENABLED:-true}"
export EJBCA_CLI_DEFAULT_USERNAME="${EJBCA_CLI_DEFAULT_USERNAME:-ejbca}"
export EJBCA_CLI_DEFAULT_PASSWORD="${EJBCA_CLI_DEFAULT_PASSWORD:-ejbca}"
export LOG_LEVEL_APP="${LOG_LEVEL_APP:-INFO}" LOG_LEVEL_SERVER="${LOG_LEVEL_SERVER:-INFO}"
export LOG_LEVEL_SERVER_SUBSYSTEMS="${LOG_LEVEL_SERVER_SUBSYSTEMS:-WARN}"
export ADMINWEB_ACCESS="${ADMINWEB_ACCESS:-true}" OBSERVABLE_BIND="${OBSERVABLE_BIND:-127.0.0.1}"
export APPSERVER_DEPLOYMENT_TIMEOUT="${APPSERVER_DEPLOYMENT_TIMEOUT:-300}"
export MAX_CONNECTIONS="${MAX_CONNECTIONS:-2000}" NO_REQUEST_TIMEOUT="${NO_REQUEST_TIMEOUT:-5000}"
export SMTP_FROM="${SMTP_FROM:-no-reply@${HTTPSERVER_HOSTNAME}}"
GRACE_PERIOD_TIMEOUT_SECONDS="${GRACE_PERIOD_TIMEOUT_SECONDS:-30}"
GRACE_PERIOD_SPENT_DELAYED_SECONDS="${GRACE_PERIOD_SPENT_DELAYED_SECONDS:-4}"
export TRANSACTION_NODE_ID
TRANSACTION_NODE_ID="$(printf '%s' "${HOSTNAME:-localhost}" | sha256sum | cut -c1-23)"
TLS_CIPHER_SUITE_FILTER="TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256:TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384:TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256:TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA384:TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256:TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384:TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256:TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA384:TLS_DHE_RSA_WITH_AES_128_GCM_SHA256:TLS_DHE_RSA_WITH_AES_256_GCM_SHA384"
baseDn=",O=EJBCA Container Quickstart,UID=c-0$(head -c 64 /dev/urandom | tr -dc 'a-z0-9' | head -c 16)"
proxied=false
[[ -n "${PROXY_AJP_BIND:-}" || -n "${PROXY_HTTP_BIND:-}" ]] && proxied=true

# TLS_SETUP_ENABLED: "simple" and "later" grant SuperAdmin to public access (over HTTPS, or over
# anything behind a proxy); "later" also skips creating a ManagementCA. Anything else ("true")
# stages a SuperAdmin client certificate enrolment.
case "$TLS_SETUP_ENABLED" in
    simple|later)
        if [[ -z "${INITIAL_ADMIN:-}" ]]; then
            if [[ $proxied == true ]]; then INITIAL_ADMIN=";PublicAccessAuthenticationToken:TRANSPORT_ANY;"
            else INITIAL_ADMIN=";PublicAccessAuthenticationToken:TRANSPORT_CONFIDENTIAL;"; fi
        fi
        export INITIAL_ADMIN
        [[ "$TLS_SETUP_ENABLED" == later ]] && export NO_CREATE_CA=true
        ;;
esac

# ---- database ---------------------------------------------------------------------------------------

if [[ "$DATABASE_JDBC_URL" == jdbc:mysql:* ]]; then
    export DATABASE_JDBC_URL="${DATABASE_JDBC_URL/jdbc:mysql:/jdbc:mariadb:}"
    log WARN "'jdbc:mysql:' is deprecated; using 'jdbc:mariadb:' instead."
fi
case "$DATABASE_JDBC_URL" in
    jdbc:mariadb:*)
        log INFO "MariaDB/MySQL database."
        export DATABASE_JDBC_DRIVER_NAME=mariadb DATABASE_JDBC_ISOLATION=TRANSACTION_REPEATABLE_READ
        export DATABASE_CONNECTION_CHECK="SELECT 1;" DATABASE_EXCEPTION_SORTER=org.jboss.jca.adapters.jdbc.extensions.mysql.MySQLExceptionSorter
        dbName=mysql ;;
    jdbc:postgresql:*)
        log INFO "PostgreSQL database."
        export DATABASE_JDBC_DRIVER_NAME=postgresql DATABASE_JDBC_ISOLATION=TRANSACTION_REPEATABLE_READ
        export DATABASE_CONNECTION_CHECK="SELECT 1;" DATABASE_EXCEPTION_SORTER=org.jboss.jca.adapters.jdbc.extensions.postgres.PostgreSQLExceptionSorter
        dbName=postgres ;;
    jdbc:h2:*)
        log WARN "Using the H2 database, which is only suitable for testing. Set DATABASE_JDBC_URL, DATABASE_USER and DATABASE_PASSWORD."
        unset DATABASE_USER DATABASE_PASSWORD DATABASE_JDBC_DRIVER_NAME DATABASE_CONNECTION_CHECK
        dbName=h2 ;;
    *)
        log ERROR "Unsupported DATABASE_JDBC_URL '${DATABASE_JDBC_URL%%:*}:${DATABASE_JDBC_URL#*:}'. This image bundles H2, MariaDB and PostgreSQL drivers."
        exit 1 ;;
esac

# ---- JVM --------------------------------------------------------------------------------------------

if [[ -z "${JAVA_OPTS_CUSTOM:-}" ]]; then
    # Heap from the container memory limit; the JVM reads cgroup v1/v2 limits itself.
    JAVA_OPTS_CUSTOM="-Xms128m -XX:MaxRAMPercentage=${JVM_MAX_RAM_PERCENTAGE:-60} -Xss256k -XX:MetaspaceSize=160m -XX:MaxMetaspaceSize=${JVM_MAX_METASPACE:-512m}"
fi
JAVA_OPTS_CUSTOM="$JAVA_OPTS_CUSTOM -XX:+UseParallelGC -XX:GCTimeRatio=4 -XX:AdaptiveSizePolicyWeight=90 -XX:MinHeapFreeRatio=10 -XX:MaxHeapFreeRatio=20"
if [[ "${DEBUG:-}" == true ]]; then JAVA_OPTS_CUSTOM="$JAVA_OPTS_CUSTOM -XX:+CrashOnOutOfMemoryError"
else JAVA_OPTS_CUSTOM="$JAVA_OPTS_CUSTOM -XX:+ExitOnOutOfMemoryError"; fi
[[ "${DEBUG:-}" == full ]] && JAVA_OPTS_CUSTOM="$JAVA_OPTS_CUSTOM -Djavax.net.debug=ssl:all"
noIpv6=true
[[ -s /proc/net/if_inet6 ]] && noIpv6=false
JAVA_OPTS_CUSTOM="$JAVA_OPTS_CUSTOM -Djdk.tls.ephemeralDHKeySize=2048 -Djava.net.preferIPv4Stack=${noIpv6} -Dcontainer.database.name=${dbName}"
[[ "${METRICS_ENABLED:-false}" == true ]] && JAVA_OPTS_CUSTOM="$JAVA_OPTS_CUSTOM -Dwildfly.statistics-enabled=true"

# Extra CA certificates for outbound TLS (e.g. to an LDAP or OCSP responder).
extraTrust=("$baseDir"/secrets/external/ca/ts/*)
if [[ -f "${extraTrust[0]}" ]]; then
    cp "$JAVA_HOME/lib/security/cacerts" "$tempDir/cacerts"
    n=0
    for f in "${extraTrust[@]}"; do
        keytool -importcert -noprompt -storepass changeit -alias "external-$((n++))" -file "$f" \
            -keystore "$tempDir/cacerts" 2>&1 | log DEBUG
    done
    JAVA_OPTS_CUSTOM="$JAVA_OPTS_CUSTOM -Djavax.net.ssl.trustStore=$tempDir/cacerts -Djavax.net.ssl.trustStorePassword=changeit"
    log INFO "Added ${n} external CA certificate(s) to the JVM truststore."
fi

export JAVA_OPTS="$JAVA_OPTS_CUSTOM -Djboss.modules.system.pkgs=org.jboss.byteman -Djava.awt.headless=true"
export JAVA_OPTS_WILDFLYCLI="-Xms32m -Xmx64m -XX:MaxMetaspaceSize=96m -XX:TieredStopAtLevel=1 -XX:ParallelGCThreads=1"
export JAVA_OPTS_EJB_CLI="-Xms32m -Xmx96m -XX:MaxMetaspaceSize=128m -XX:TieredStopAtLevel=1 -XX:ParallelGCThreads=1"

# ---- application configuration ----------------------------------------------------------------------

set_property "$confDir/database.properties" database.name "$dbName"
set_property "$confDir/web.properties" httpsserver.hostname "$HTTPSERVER_HOSTNAME"
set_property "$confDir/ejbca.properties" ejbca.cli.defaultusername "$EJBCA_CLI_DEFAULT_USERNAME"
set_property "$confDir/ejbca.properties" ejbca.cli.defaultpassword "$EJBCA_CLI_DEFAULT_PASSWORD"
if [[ -n "${PASSWORD_ENCRYPTION_KEY:-}" ]]; then
    log INFO "Setting password.encryption.key from PASSWORD_ENCRYPTION_KEY."
    set_property "$confDir/cesecore.properties" password.encryption.key "$PASSWORD_ENCRYPTION_KEY"
fi
[[ -n "${EJBCA_RNGALGORITHM:-}" ]] && set_property "$confDir/cesecore.properties" ca.rngalgorithm "$EJBCA_RNGALGORITHM"
if [[ "${LOG_AUDIT_TO_DB^^}" == TRUE ]]; then
    set_property "$confDir/cesecore.properties" securityeventsaudit.implementation.1 org.cesecore.audit.impl.integrityprotected.IntegrityProtectedDevice
else
    set_property "$confDir/cesecore.properties" securityeventsaudit.implementation.1 null
fi
[[ "${OCSP_CHECK_SIGN_CERT_VALIDITY^^}" == FALSE ]] && set_property "$confDir/ocsp.properties" ocsphealthcheck.checkSigningCertificateValidity false
[[ -n "${OCSP_SIGNATUREALGORITHM:-}" ]] && set_property "$confDir/ocsp.properties" ocsp.signaturealgorithm "$OCSP_SIGNATUREALGORITHM"

plugins=("$baseDir"/ejbca/plugins/*.jar)
if [[ -f "${plugins[0]}" ]]; then
    log INFO "Importing ${#plugins[@]} plugin(s) from $baseDir/ejbca/plugins."
    cp "${plugins[@]}" "$baseDir/ejbca/dist/ejbca.ear/lib/"
    set_property "$confDir/web.properties" web.manualclasspathsenabled true
fi

health_set_down true
rm -f "$deployDir"/*.failed "$deployDir"/*.deployed "$deployDir"/*.isdeploying "$deployDir"/*.pending
ln -sfn "$baseDir/ejbca/dist/ejbca.ear" "$deployDir/ejbca.ear"
cp "$appserver/standalone/configuration/standalone.xml.original" "$appserver/standalone/configuration/standalone.xml"
rm -f "$appserver/standalone/configuration/keystore.p12" "$appserver/standalone/configuration/truststore.p12"

[[ -n "${HIGH_AVAILABILITY:-}" ]] && log WARN "HIGH_AVAILABILITY is not supported by this image and is ignored."

# ---- post-deployment setup --------------------------------------------------------------------------

configure_connectivity() {
    local configDir="$appserver/standalone/configuration" ksPass tsPass
    if [[ "${ADMINWEB_ACCESS,,}" == false ]]; then disable_adminweb; fi
    if [[ -n "${PROXY_AJP_BIND:-}" ]]; then
        enable_proxy_ajp
        init_rbac
    elif [[ -n "${PROXY_HTTP_BIND:-}" ]]; then
        enable_proxy_http
        init_rbac
    else
        ksPass="$(random_secret)"
        tsPass="$(random_secret)"
        local persistent="$baseDir/secrets/persistent/tls/${HTTPSERVER_HOSTNAME}/server"
        if keystore_import "$baseDir/secrets/external/tls/ks/server" "$configDir/keystore.p12" "$ksPass"; then
            log INFO "Using the externally provided TLS keystore."
        elif keystore_import "$persistent" "$configDir/keystore.p12" "$ksPass"; then
            log INFO "Using the TLS keystore generated on a previous start."
        else
            ensure_management_ca
            if issue_tls_from_management_ca "$persistent" && keystore_import "$persistent" "$configDir/keystore.p12" "$ksPass"; then
                log INFO "Using a TLS keystore issued by ManagementCA."
            else
                self_signed_tls "$persistent"
                keystore_import "$persistent" "$configDir/keystore.p12" "$ksPass" || return 1
                log WARN "Using a self-signed TLS keystore."
            fi
        fi
        init_rbac
        build_truststore "$configDir/truststore.p12" "$tsPass" || true
        enable_http_https "$ksPass" "$tsPass" || return 1
    fi
    apply_reqcert
}

post_deploy() {
    log INFO "Application deployed; configuring listeners, TLS and access."
    [[ -n "${ALLOWED_HOSTNAMES:-}" ]] && enable_allowed_host_checker
    if ! configure_connectivity; then
        log ERROR "Failed to configure connectivity; shutting down."
        appserver_shutdown 5
        return 1
    fi
    # EJBCA rereads web.properties within 5 seconds; don't report healthy before that.
    sleep 5
    health_set_down false
    log INFO "Health check now reports application status at /ejbca/publicweb/healthcheck/ejbcahealth."
    [[ -n "$enrollmentInfo" ]] && printf '%s\n' "$enrollmentInfo" | log INFO
    log INFO "Admin UI: https://${HTTPSERVER_HOSTNAME}:8443/ejbca/adminweb/ (adapt host and port to your mapping)."
}

deployment_monitor() {
    local waited=0
    while (( waited < APPSERVER_DEPLOYMENT_TIMEOUT + 30 )); do
        case "$(deployment_state)" in
            deployed) post_deploy; return ;;
            failed) log ERROR "Deployment of ejbca.ear failed."; appserver_shutdown 3; return 1 ;;
        esac
        sleep 2; waited=$((waited + 2))
    done
    log ERROR "Timed out waiting for ejbca.ear to deploy."
    appserver_shutdown 3
}

graceful_shutdown() {
    local timeout="$1" delay="$2"
    health_set_down true
    if (( delay > 0 )); then
        log INFO "Caught signal; shutting down in ${delay}s."
        sleep "$delay"
        timeout=$((timeout - delay))
    fi
    appserver_shutdown "$((timeout > 1 ? timeout - 1 : 0))"
}
trap 'graceful_shutdown "$GRACE_PERIOD_TIMEOUT_SECONDS" "$GRACE_PERIOD_SPENT_DELAYED_SECONDS"' TERM
trap 'graceful_shutdown "$GRACE_PERIOD_TIMEOUT_SECONDS" 0' INT

deployment_monitor &
monitorPid=$!

log INFO "Starting WildFly with EJBCA $(cat "$baseDir/ejbca/VERSION" 2>/dev/null)."
"$appserver/bin/standalone.sh" -b 0.0.0.0 --server-config=standalone.xml &
appserverPid=$!
# wait returns early when a trapped signal arrives, so keep waiting until the server has exited.
while kill -0 "$appserverPid" 2>/dev/null; do
    wait "$appserverPid"
    exitValue=$?
done
log INFO "Application server stopped."
kill "$monitorPid" 2>/dev/null
rm -rf "$tempDir"
exit "${exitValue:-0}"
