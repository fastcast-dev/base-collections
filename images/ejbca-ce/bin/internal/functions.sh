#!/bin/bash
# Helpers for start.sh. Written for this repo; see README.md for the env-var contract.
# Globals (baseDir, appserver, confDir, deployDir, tempDir, baseDn) are set by start.sh.
# shellcheck disable=SC2154,SC2034

# log LEVEL [message...]; with no message, logs each line of stdin.
log() {
    local level="${1:-INFO}"; shift
    if [[ "$level" == DEBUG && "${DEBUG:-}" != true && "${DEBUG:-}" != full ]]; then
        [[ $# -eq 0 ]] && cat >/dev/null
        return 0
    fi
    if [[ $# -gt 0 ]]; then
        printf '%s %-5s [start.sh] %s\n' "$(date -u '+%Y-%m-%d %H:%M:%S')" "$level" "$*"
    else
        local line
        while IFS= read -r line; do
            printf '%s %-5s [start.sh] %s\n' "$(date -u '+%Y-%m-%d %H:%M:%S')" "$level" "$line"
        done
    fi
}

random_secret() { head -c 18 /dev/urandom | base64 | tr -d '\n/+='; }

# Set key=value in a properties file, replacing any existing (or commented-out) definition.
set_property() {
    local file="$1" key="$2" value="$3" tmp
    tmp="$(mktemp -p "$tempDir")"
    grep -vE "^[#[:space:]]*${key//./\\.}[[:space:]]*=" "$file" > "$tmp" || true
    printf '%s=%s\n' "$key" "$value" >> "$tmp"
    cat "$tmp" > "$file" && rm -f "$tmp"
}

unset_property() {
    local file="$1" key="$2" tmp
    tmp="$(mktemp -p "$tempDir")"
    grep -vE "^[[:space:]]*${key//./\\.}[[:space:]]*=" "$file" > "$tmp" || true
    cat "$tmp" > "$file" && rm -f "$tmp"
}

health_set_down() { printf 'DOWN_FOR_MAINTENANCE=%s\n' "$1" > "$confDir/maintenance.properties"; }

# EJBCA EJB CLI over the local remoting listener (127.0.0.1:4447).
ejbca_cli() {
    java ${JAVA_OPTS_EJB_CLI} -Dlog4j1.compatibility=true \
        -jar "$baseDir/ejbca/dist/ejbca-ejb-cli/ejbca-ejb-cli.jar" "$@" 2>&1 \
        | grep -vE 'ConfigurationHolder|FluentPropertyBeanIntrospector'
    return "${PIPESTATUS[0]}"
}

# WildFly CLI against the running server. Commands are read from stdin.
appserver_cli() {
    local file
    file="$(mktemp "$tempDir/cli.XXXXXX")"
    cat > "$file"
    JAVA_OPTS="$JAVA_OPTS_WILDFLYCLI" "$appserver/bin/jboss-cli.sh" --connect --controller=127.0.0.1:9990 --file="$file" 2>&1 \
        | grep -vE '"outcome" => "success"|^\{$|^\}$|^ *"result" =>|^The batch executed successfully|process-state' | log INFO
    local rc="${PIPESTATUS[0]}"
    rm -f "$file"
    return "$rc"
}

appserver_shutdown() { printf ':shutdown(timeout=%s)\n' "${1:-0}" | appserver_cli >/dev/null 2>&1; }

deployment_state() {
    if [[ -e "$deployDir/ejbca.ear.deployed" ]]; then echo deployed
    elif [[ -e "$deployDir/ejbca.ear.failed" ]]; then echo failed
    else echo pending; fi
}

# ---- listeners -----------------------------------------------------------------------------------

listener_opts() { printf 'allow-encoded-slash=true,max-connections=%s,no-request-timeout=%s' "$MAX_CONNECTIONS" "$NO_REQUEST_TIMEOUT"; }

enable_proxy_ajp() {
    log INFO "Enabling AJP listener on ${PROXY_AJP_BIND}:8009."
    appserver_cli <<EOF
batch
/interface=proxy-ajp:add(inet-address=${PROXY_AJP_BIND})
/socket-binding-group=standard-sockets/socket-binding=proxy-ajp:add(interface=proxy-ajp,port=8009)
/subsystem=undertow/server=default-server/ajp-listener=proxy-ajp-listener:add(socket-binding=proxy-ajp,scheme=https,$(listener_opts))
run-batch
EOF
}

enable_proxy_http() {
    log INFO "Enabling HTTP proxy listeners on ${PROXY_HTTP_BIND}:8081 (http) and ${PROXY_HTTP_BIND}:8082 (https terminated upstream)."
    appserver_cli <<EOF
batch
/interface=proxy-http:add(inet-address=${PROXY_HTTP_BIND})
/socket-binding-group=standard-sockets/socket-binding=proxy-http:add(interface=proxy-http,port=8081)
/socket-binding-group=standard-sockets/socket-binding=proxy-https:add(interface=proxy-http,port=8082)
/subsystem=undertow/server=default-server/http-listener=proxy-https-listener:add(socket-binding=proxy-https,proxy-address-forwarding=true,certificate-forwarding=true,secure=true,$(listener_opts))
/subsystem=undertow/server=default-server/http-listener=proxy-http-listener:add(socket-binding=proxy-http,proxy-address-forwarding=true,redirect-socket=proxy-https,$(listener_opts))
run-batch
EOF
}

enable_http_https() {
    local ksPass="$1" tsPass="$2"
    local trust="" want="false"
    if [[ -f "$appserver/standalone/configuration/truststore.p12" ]]; then
        trust="/subsystem=elytron/key-store=httpsTS:add(path=truststore.p12,relative-to=jboss.server.config.dir,credential-reference={clear-text=\"${tsPass}\"},type=PKCS12)
/subsystem=elytron/trust-manager=httpsTM:add(key-store=httpsTS)"
        want="true"
    fi
    log INFO "Enabling HTTP listener on 0.0.0.0:8080 and HTTPS listener on 0.0.0.0:8443 (client certificate requested: ${want})."
    appserver_cli <<EOF
batch
/subsystem=elytron/key-store=httpsKS:add(path=keystore.p12,relative-to=jboss.server.config.dir,credential-reference={clear-text="${ksPass}"},type=PKCS12)
/subsystem=elytron/key-manager=httpsKM:add(key-store=httpsKS,algorithm=SunX509,credential-reference={clear-text="${ksPass}"})
${trust}
/subsystem=elytron/server-ssl-context=httpsSSC:add(key-manager=httpsKM,protocols=["TLSv1.3","TLSv1.2"],$( [[ $want == true ]] && echo 'trust-manager=httpsTM,need-client-auth=false,want-client-auth=true,authentication-optional=true,' )cipher-suite-filter="${TLS_CIPHER_SUITE_FILTER}",cipher-suite-names="TLS_AES_256_GCM_SHA384:TLS_AES_128_GCM_SHA256:TLS_CHACHA20_POLY1305_SHA256")
/socket-binding-group=standard-sockets/socket-binding=https:add(interface=public,port=8443)
/socket-binding-group=standard-sockets/socket-binding=http:add(interface=public,port=8080)
/subsystem=undertow/server=default-server/https-listener=https:add(socket-binding=https,ssl-context=httpsSSC,enable-http2=true,$(listener_opts))
/subsystem=undertow/server=default-server/http-listener=default:add(socket-binding=http,redirect-socket=https,enable-http2=true,$(listener_opts))
run-batch
EOF
}

disable_adminweb() {
    log INFO "Restricting /ejbca/adminweb to localhost (ADMINWEB_ACCESS=false)."
    appserver_cli <<'EOF'
batch
/subsystem=undertow/configuration=filter/expression-filter=local-only:add(expression="ip-access-control(default-allow=false, acl={'127.0.0.0/8 allow'})")
/subsystem=undertow/server=default-server/host=default-host/filter-ref=local-only:add(predicate="path-prefix(/ejbca/adminweb)")
run-batch
EOF
}

enable_allowed_host_checker() {
    log INFO "Host checker enabled; allowed host:ports: ${ALLOWED_HOSTNAMES}."
    appserver_cli <<EOF
batch
/subsystem=undertow/configuration=filter/expression-filter=allowed-host-checker:add(expression="not(contains(search={${ALLOWED_HOSTNAMES}}, value=%{i,host})) -> response-code(403)")
/subsystem=undertow/server=default-server/host=default-host/filter-ref=allowed-host-checker:add
run-batch
EOF
}

# ---- TLS keystores ----------------------------------------------------------------------------------

# keystore_import <base> <dest.p12> <dest-pass>: converts <base>.p12 or <base>.jks (password in
# <base>.storepasswd, or APPSERVER_KEYSTORE_SECRET) to a PKCS#12 file with a new password.
keystore_import() {
    local base="$1" dest="$2" destPass="$3" src="" type="" srcPass
    if [[ -f "$base.p12" ]]; then src="$base.p12"; type=PKCS12
    elif [[ -f "$base.jks" ]]; then src="$base.jks"; type=JKS
    else return 1; fi
    if [[ -n "${APPSERVER_KEYSTORE_SECRET:-}" ]]; then srcPass="$APPSERVER_KEYSTORE_SECRET"
    elif [[ -f "$base.storepasswd" ]]; then srcPass="$(cat "$base.storepasswd")"
    else log WARN "No password for $src (set APPSERVER_KEYSTORE_SECRET or provide ${base}.storepasswd)."; return 1; fi
    rm -f "$dest"
    keytool -importkeystore -noprompt -srckeystore "$src" -srcstoretype "$type" -srcstorepass "$srcPass" \
        -destkeystore "$dest" -deststoretype PKCS12 -deststorepass "$destPass" 2>&1 | log DEBUG
    [[ -s "$dest" ]]
}

ensure_management_ca() {
    local existing
    existing="$(ejbca_cli ca listcas | sed -n 's/.*CA Name: //p')"
    [[ -n "$existing" ]] && return 0
    if [[ "${NO_CREATE_CA:-}" == true ]]; then
        log INFO "Fresh installation; NO_CREATE_CA=true so no ManagementCA is created."
        return 0
    fi
    log INFO "Fresh installation detected: creating ManagementCA."
    ejbca_cli ca init --caname ManagementCA --dn "CN=ManagementCA${baseDn}" --tokenType soft \
        --tokenPass "${CA_KEYSTOREPASS:-foo123}" --keytype ECDSA --keyspec P-384 -v 3652 --policy null \
        -s SHA256WithECDSA -type x509 | log INFO
    if [[ -z "${INITIAL_ADMIN:-}" ]]; then
        local code; code="$(random_secret)"
        ejbca_cli ra addendentity --username superadmin --dn "CN=SuperAdmin${baseDn}" --caname ManagementCA \
            --type 1 --token P12 --password "$code" | log INFO
        export INITIAL_ADMIN="ManagementCA;CertificateAuthenticationToken:WITH_COMMONNAME;SuperAdmin"
        enrollmentInfo="Enrol the initial SuperAdmin client certificate at
  https://${HTTPSERVER_HOSTNAME}/ejbca/ra/enrollwithusername.xhtml?username=superadmin
  enrolment code: ${code}"
    fi
}

# Issue a TLS keystore for HTTPSERVER_HOSTNAME from ManagementCA into <base>.p12/.storepasswd.
issue_tls_from_management_ca() {
    local base="$1" pass entity="$HTTPSERVER_HOSTNAME"
    ejbca_cli ca listcas | grep -q 'CA Name: ManagementCA$' || return 1
    [[ "$entity" == ejbca ]] && entity="ejbca-instance-tls"
    pass="$(random_secret)"
    ejbca_cli ra addendentity --username "$entity" --dn "CN=${HTTPSERVER_HOSTNAME}${baseDn}" --caname ManagementCA \
        --type 1 --token P12 --password "$pass" --altname "dnsName=${HTTPSERVER_HOSTNAME}" --certprofile SERVER | log DEBUG
    ejbca_cli ra setendentitystatus --username "$entity" -S 10 | log DEBUG
    ejbca_cli ra setclearpwd --username "$entity" --password "$pass" | log DEBUG
    ejbca_cli batch --username "$entity" --keyalg "${APP_TLS_KEY_ALG:-ECDSA}" --keyspec "${APP_TLS_KEY_SPEC:-P-384}" -dir "$tempDir/" | log DEBUG
    [[ -f "$tempDir/$entity.p12" ]] || { log WARN "Unable to issue a TLS certificate from ManagementCA."; return 1; }
    mkdir -p "$(dirname "$base")"
    mv "$tempDir/$entity.p12" "$base.p12"
    printf '%s' "$pass" > "$base.storepasswd" && chmod 440 "$base.storepasswd"
    log INFO "Issued TLS keystore ${base}.p12 from ManagementCA (password in ${base}.storepasswd)."
}

self_signed_tls() {
    local base="$1" pass; pass="$(random_secret)"
    mkdir -p "$(dirname "$base")"
    keytool -genkeypair -alias "$HTTPSERVER_HOSTNAME" -keyalg EC -groupname secp384r1 -sigalg SHA384withECDSA \
        -validity 365 -dname "CN=${HTTPSERVER_HOSTNAME}" -ext "SAN=dns:${HTTPSERVER_HOSTNAME}" \
        -keystore "$base.p12" -storetype PKCS12 -storepass "$pass" 2>&1 | log DEBUG
    printf '%s' "$pass" > "$base.storepasswd" && chmod 440 "$base.storepasswd"
}

# Truststore for client certificate auth: every CA in EJBCA plus PEM/DER files in secrets/external/tls/cas.
build_truststore() {
    local dest="$1" pass="$2" name f n=0
    rm -f "$dest"
    while IFS= read -r name; do
        [[ -z "$name" ]] && continue
        f="$tempDir/ca-$n.pem"
        if ejbca_cli ca getcacert --caname "$name" -f "$f" >/dev/null && [[ -s "$f" ]]; then
            keytool -importcert -noprompt -alias "ejbca-ca-$n" -file "$f" -keystore "$dest" -storetype PKCS12 -storepass "$pass" 2>&1 | log DEBUG
            n=$((n + 1))
        fi
    done < <(ejbca_cli ca listcas | sed -n 's/.*CA Name: //p')
    for f in "$baseDir"/secrets/external/tls/cas/*; do
        [[ -f "$f" ]] || continue
        keytool -importcert -noprompt -alias "external-$n" -file "$f" -keystore "$dest" -storetype PKCS12 -storepass "$pass" 2>&1 | log DEBUG
        n=$((n + 1))
    done
    [[ $n -gt 0 ]] && log INFO "Truststore for client certificate authentication holds ${n} CA certificate(s)."
    [[ -s "$dest" ]]
}

# ---- RBAC -------------------------------------------------------------------------------------------

# Add INITIAL_ADMIN ("<ca>;<match-with>;<value>") to the Super Administrator Role, but only while the
# installation still has nothing but the default roles and the CLI user.
init_rbac() {
    local others admins
    others="$(ejbca_cli roles listroles | grep -E '^[[:space:]]*"?[A-Za-z]' | grep -vE 'Super Administrator Role|Public Access Role|^Using|Listing' || true)"
    [[ -n "$others" ]] && return 0
    admins="$(ejbca_cli roles listadmins --role 'Super Administrator Role' | grep -vE 'USERNAME TYPE_EQUALCASE "ejbca"|^Using' | grep -E 'TYPE_' || true)"
    [[ -n "$admins" ]] && return 0
    local ca with value
    IFS=';' read -r ca with value <<< "${INITIAL_ADMIN:-;PublicAccessAuthenticationToken:TRANSPORT_CONFIDENTIAL;}"
    log INFO "Adding initial Super Administrator role member (${INITIAL_ADMIN})."
    ejbca_cli roles addrolemember --namespace "" --role "Super Administrator Role" --caname "$ca" \
        --with "$with" --value "$value" --description "Initial RoleMember." | log INFO \
        || log ERROR "Failed to add the initial role member."
}

# web.reqcert=false lets public-access SuperAdmins use the Admin UI without a client certificate.
apply_reqcert() {
    if ejbca_cli roles listadmins --role 'Super Administrator Role' | grep -qE 'TRANSPORT_[A-Z]+ +TYPE_'; then
        set_property "$confDir/web.properties" web.reqcert false
    else
        unset_property "$confDir/web.properties" web.reqcert
    fi
}
