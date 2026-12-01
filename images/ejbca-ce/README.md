# ejbca-ce

Keyfactor [EJBCA Community Edition](https://github.com/Keyfactor/ejbca-ce), built from source and run on Wolfi WildFly, on Chainguard bases. It replaces `keyfactor/ejbca-ce`.

> **EJBCA CE is not intended for production use.** Keyfactor says so of the Community Edition. This image is a reference build for evaluation and testing.

| | |
|---|---|
| Upstream | `Keyfactor/ejbca-ce` tag `r9.6.3`, commit `a46c89e0c6b670c3c4a1cf267380abf1ae181424`; image `keyfactor/ejbca-ce:9.6.3` |
| Licence | LGPL-2.1-or-later |
| Builder | `cgr.dev/${CG_ORG}/jdk:openjdk-21.0.13.0.3-dev` with Wolfi `gradle-8` 8.14.3 |
| Runtime | `cgr.dev/${CG_ORG}/static`, plus a root filesystem of Wolfi packages (`openjdk-21-jre`, `wildfly-openjdk-21=39.0.1`, `bash`, `busybox`). There is no apk-tools in the image |
| App server | WildFly 39.0.1.Final, the same version as upstream, at `/usr/share/wildfly`, symlinked as `/opt/keyfactor/appserver` |
| User | `10001:0`, as upstream. Writable paths are group 0 with `g=u`, so arbitrary UIDs (OpenShift) work |
| CMD | `["/opt/keyfactor/bin/start.sh"]`, as upstream |
| Ports | 8080, 8443, 8009 (`PROXY_AJP_BIND`), 8081/8082 (`PROXY_HTTP_BIND`), and 8090 on `OBSERVABLE_BIND` for `/health` and `/metrics` |
| Paths | `/opt/keyfactor/{bin,ejbca/conf,ejbca/plugins,ejbca/dist}`, `/mnt/persistent` (volume), `/mnt/external/secrets/{tls/ks,tls/ts,tls/cas,vault,ca/ts}`, `/etc/ejbca/conf` |
| Databases | H2 (default, testing only), MariaDB Connector/J 3.5.11, PostgreSQL JDBC 42.7.14 |

**Why a shell:** `start.sh` orchestrates WildFly, the EJBCA CLI and keytool, and WildFly's own launcher (`standalone.sh`) is a shell script. The image has bash and busybox, but no package manager or build tools.

## Build and test

```sh
make build IMAGE=ejbca-ce CG_ORG=<org>
make test  IMAGE=ejbca-ce CG_ORG=<org>   # needs local/ejbca-cert-manager-issuer:2.2.2 built for the cluster step
make scan  IMAGE=ejbca-ce
```

`test.sh` runs in four steps:

1. Image checks.
2. H2: health, Admin UI, RA, a ManagementCA-issued TLS certificate, and a restart that must reuse state.
3. PostgreSQL.
4. On OrbStack: the Chainguard cert-manager chart, the issuer image via its upstream chart, and this EJBCA. The Issuer must reach `Ready=True` and a `Certificate` must be issued and chain to ManagementCA.

## Run

```sh
docker run -p 8080:8080 -p 8443:8443 -e HTTPSERVER_HOSTNAME=localhost local/ejbca-ce:9.6.3
# Admin UI: https://localhost:8443/ejbca/adminweb/   Health: http://localhost:8080/ejbca/publicweb/healthcheck/ejbcahealth
```

## Startup and env vars

Keyfactor's container scripts aren't published as source; they exist only inside their image. `bin/start.sh` and `bin/internal/functions.sh` are a reimplementation written for this repo. They keep the upstream names, defaults and behaviour:

- **Database:** `DATABASE_JDBC_URL` (`jdbc:h2|mariadb|mysql|postgresql:`), `DATABASE_USER`, `DATABASE_PASSWORD`, `DATABASE_MAX_POOL_SIZE`.
- **TLS and access:**
  - `TLS_SETUP_ENABLED`: `simple` (the image default) or `later` gives SuperAdmin to public access; `later` also skips creating ManagementCA; `true` stages a SuperAdmin certificate enrolment.
  - `INITIAL_ADMIN`, `HTTPSERVER_HOSTNAME`, `ADMINWEB_ACCESS`, `ALLOWED_HOSTNAMES`, `APPSERVER_KEYSTORE_SECRET`.
  - TLS keystore source, first match wins: `secrets/external/tls/ks/server.{p12,jks}`, then the keystore persisted from a previous start, then one issued by ManagementCA, then self-signed.
- **Proxying:** `PROXY_AJP_BIND`, `PROXY_HTTP_BIND`.
- **EJBCA config:** `PASSWORD_ENCRYPTION_KEY`, `EJBCA_CLI_DEFAULT_USERNAME`/`_PASSWORD`, `EJBCA_RNGALGORITHM`, `LOG_AUDIT_TO_DB`, `OCSP_CHECK_SIGN_CERT_VALIDITY`, `OCSP_SIGNATUREALGORITHM`, and plugins from `/opt/keyfactor/ejbca/plugins`.
- **Logging and server:** `LOG_LEVEL_APP`, `LOG_LEVEL_SERVER`, `LOG_LEVEL_SERVER_SUBSYSTEMS`, `LOG_LEVEL_APP_WS_TRANSACTIONS`, `SMTP_*`, `EJB_THREAD_POOL_COUNT`, `MAX_CONNECTIONS`, `NO_REQUEST_TIMEOUT`, `APPSERVER_DEPLOYMENT_TIMEOUT`, `OBSERVABLE_BIND`, `METRICS_ENABLED`, `JAVA_OPTS_CUSTOM`, `DEBUG`.
- **Graceful shutdown:** `GRACE_PERIOD_TIMEOUT_SECONDS`, `GRACE_PERIOD_SPENT_DELAYED_SECONDS`.
- **Extra trust:** vault env files (`secrets/external/vault/*.env`) and extra outbound trust (`secrets/external/ca/ts`).
- **`CA_KEYSTOREPASS`:** neither upstream 9.6.3 nor EJBCA 9.6 reads it. Here it sets the ManagementCA soft-token password; upstream hard-codes `foo123`.

**Not supported:** these are ignored, with a warning where relevant.

- `HIGH_AVAILABILITY`/JGroups clustering;
- HSM/PKCS#11 (`HSM_*`, the P11 proxy);
- MSSQL/Oracle drivers and `APPSERVER_USE_MANAGED_ID`;
- `LOG_STORAGE_*` (logs go to stdout only);
- `ENABLE_DATABASE_SCHEMA_N_CONN_TEST`;
- `ENABLE_FEATURE_EIDAS`;
- configdump and cluster-upgrade hooks.

## Deviations from upstream

| Area | Upstream | Here |
|---|---|---|
| OS and JVM | AlmaLinux 9.7, jlinked JRE 21.0.10 | Wolfi; `openjdk-21-jre` 21.0.13 (full JRE, a dependency of the WildFly package) |
| WildFly | Galleon-trimmed 39.0.1 at `/opt/keyfactor/wildfly-39.0.1.Final` | Wolfi `wildfly-openjdk-21` 39.0.1-r12 (full distribution) at `/usr/share/wildfly`; both upstream paths are symlinks. `resteasy-crypto` is removed so BouncyCastle doesn't clash (upstream's trim also omits it) |
| Config | Keyfactor's own `standalone.xml` | Stock Wolfi `standalone.xml` plus `wildfly/configure.cli`, with the same env expressions, datasource `java:/AppDS`, remoting on 127.0.0.1:4447 and observation on 8090 |
| JDBC | MariaDB 3.5.7, pgJDBC 42.7.10, MSSQL, Oracle, loaded into one module at start | MariaDB 3.5.11 and pgJDBC 42.7.14 as fixed modules (`org.mariadb.jdbc`, `org.postgresql`); no MSSQL or Oracle |
| EAR | Includes `swagger-ui.war`; `git.revision` is Keyfactor's internal commit | Production-mode build without `swagger-ui.war`; `git.revision` is the public commit |
| JVM sizing | Heap computed from the cgroup limit by script | `-XX:MaxRAMPercentage=60` (override with `JAVA_OPTS_CUSTOM`) |
| Env | | Adds `JBOSS_HOME`, `EJBCA_HOME`; `JAVA_HOME=/usr/lib/jvm/default-jvm` |

**Reproducibility:** `make repro` gives identical digests. Two things make that work: the runtime package set is locked in `APK_LOCK` in `versions.env` (regenerate it when updating; the command is in that file), and the Gradle archives are built without timestamps.

Gradle resolves nothing remotely, because EJBCA vendors its jars in `lib/`. Chainguard Libraries for Java isn't configured; the only Maven Central downloads are the two JDBC drivers, which are pinned by SHA-256.
