# EJBCA CE container research (2026-11-10)

## Upstream image

`keyfactor/ejbca-ce:9.6.3`, index `sha256:ef574ed81c1e2bb335902f1097b09f9408fe32f2c3abbccfe80999d1c9b50164`, built 2026-08-31. This was the latest release at the time of writing. It ships linux/amd64 and linux/arm64.

| | |
|---|---|
| OS | AlmaLinux 9.7 |
| JVM | Keyfactor jlinked JRE 21.0.10 at `/usr/lib/jvm/java-21-slim` |
| App server | WildFly 39.0.1.Final at `/opt/keyfactor/wildfly-39.0.1.Final`; `/opt/keyfactor/appserver` is a symlink to it |
| App | Exploded `/opt/keyfactor/ejbca/dist/ejbca.ear` (plus `ejbca-ejb-cli`, `clientToolBox`), symlinked into `standalone/deployments` at start |
| User | `10001`, gid 0. Writable directories are group 0 with `g=u` (OpenShift style) |
| CMD | `["/opt/keyfactor/bin/start.sh"]`, a bash script; no ENTRYPOINT |
| Ports | 8080, 8443, 8009 (AJP), 8081/8082 (HTTP proxy), 7600/57600 (JGroups) |
| Volume | `/mnt/persistent` (H2 database, generated TLS keystores under `secrets/`) |
| Secrets | `/opt/keyfactor/secrets/external` → `/mnt/external/secrets` (`tls/{ks,ts,cas}`, `vault/*.env`); `/opt/keyfactor/secrets/persistent` → `/mnt/persistent/secrets` |
| JDBC | H2 2.2.224 (WildFly module), plus `dbopt/{mariadb 3.5.7, postgres 42.7.10, mssql, oracle}`, linked into module `com.keyfactor.jdbc` at start |
| Config | `/opt/keyfactor/ejbca/conf/*.properties` (`/etc/ejbca/conf` symlinks here), rewritten at start from env vars |

## Startup flow (`start.sh` and `bin/internal/*`, about 2.8k lines of LGPL-2.1 bash)

1. Set env defaults: `environment-defaults` and `environment-app`.
2. Size the JVM heap from the cgroup limit.
3. Pick the JDBC driver from the `DATABASE_JDBC_URL` prefix and set `DATABASE_JDBC_DRIVER_*`, which `standalone.xml` reads.
4. Rewrite the conf properties: `PASSWORD_ENCRYPTION_KEY`, CLI credentials, `HTTPSERVER_HOSTNAME`, audit-to-DB, OCSP and RNG settings.
5. Start WildFly with a custom `standalone.xml`. It has no public listeners, internal EJB remoting on 127.0.0.1:4447, and env expressions for the datasource, mail, logging and JGroups.
6. Once `ejbca.ear.deployed` appears, the scripts use jboss-cli and `ejbca.sh`:
   - add proxy listeners, or HTTP 8080 plus HTTPS 8443;
   - for the TLS keystore, take the first that exists: external, then persistent, then one issued by ManagementCA (created if the database is empty), then self-signed;
   - add the `INITIAL_ADMIN` role member;
   - set `web.reqcert`;
   - flip `DOWN_FOR_MAINTENANCE=false` so `/ejbca/publicweb/healthcheck/ejbcahealth` returns `ALLOK`.
7. `TLS_SETUP_ENABLED` defaults to `simple` in the image (`true` in the scripts):
   - `simple`: public access is SuperAdmin over HTTPS (`TRANSPORT_CONFIDENTIAL`), or over anything (`TRANSPORT_ANY`) behind a proxy;
   - `later`: the same, but no ManagementCA is created;
   - `true`: a SuperAdmin client cert has to be enrolled.

## Source

- `github.com/Keyfactor/ejbca-ce` tag `r9.6.3` is commit `a46c89e0c6b670c3c4a1cf267380abf1ae181424` ("ECA-15129: Bump version to 9.6.3", 2026-08-31), the same day as the image. LGPL-2.1.
- Gradle 8.7 wrapper; all dependency jars are vendored in `lib/` (flatDir, no Maven fetches). `gradle ear` builds `ejbca.ear` in production mode; `:modules:ejbca-ejb-cli:build` and `:modules:clientToolBox:assemble` build the CLIs. The CLI build needs `jboss-client.jar` from a WildFly install (`APPSRV_HOME`).
- The upstream EAR also contains `swagger-ui.war`, which this build only includes when `ejbca.productionmode=false`.
- **No public Dockerfile or container scripts.** `Keyfactor/keyfactorcommunity` (9db7039) has HSM add-on Dockerfiles `FROM keyfactor/ejbca-ce` and a cert-manager deployment example, but not the base image build. The `start.sh` tree exists only inside the image.
- The source has an official chart (`charts/ejbca`, version 0.0.0). It is EE-leaning (licence, HSM sidecars) and defaults `TLS_SETUP_ENABLED=later` behind an nginx/httpd proxy.

## Decision

Approach (a): build the EAR, CLI and clientToolBox from source, and run them on Wolfi `wildfly-openjdk-21=39.0.1` (the same WildFly version). The startup layer is reimplemented in this repo. It keeps the same paths, env-var names and defaults, but is a smaller script (see README). Keyfactor's scripts are not copied.
