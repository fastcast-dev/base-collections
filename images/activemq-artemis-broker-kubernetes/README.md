# activemq-artemis-broker-kubernetes

The arkmq-org broker image for the ActiveMQ Artemis operator, rebuilt on Chainguard. It's a drop-in replacement for `quay.io/arkmq-org/arkmq-org-broker-kubernetes` (formerly `activemq-artemis-broker-kubernetes`).

| | |
|---|---|
| Upstream | `arkmq-org/activemq-artemis-broker-kubernetes-image` release `3.0.7`, commit `51e1c3a4`, on `activemq-artemis-broker-image` `3.0.7` (`a80f2176`). Quay also tags this image `artemis.2.57.0`. |
| Artemis | Apache Artemis 2.57.0, checked against Apache's published SHA-512 and its GPG signature (pinned signer fingerprint `28417C95…54868410`) |
| Licence | Apache-2.0 |
| Base | `cgr.dev/${CG_ORG}/chainguard-base`, plus pinned Wolfi packages ([`packages.lock`](packages.lock)) |
| Java | Wolfi OpenJDK 21 JRE (upstream: UBI OpenJDK 17 JDK) |
| User | `185:0` (jboss, primary group root), with group-0 `g=u` permissions for OpenShift arbitrary UIDs |
| Command | `["/opt/amq/bin/launch.sh", "start"]` |
| Ports | 1883 5445 5671 5672 7800 8080 8161 8443 8778 8888 9876 61612 61613 61616 61617 |

Pins are kept in three files:
- [`versions.env`](versions.env): source commits, Artemis checksum and signer, base digest.
- [`artifacts.lock`](artifacts.lock): every downloaded jar, with its sha256. All of them are byte-identical to upstream's copies.
- [`packages.lock`](packages.lock): the full Wolfi package closure.

## How it's built

Upstream builds this image with CEKit from two image definitions and the `cct_module` repository (ref `0.38.0-artemiscloud-3`). This Dockerfile flattens those modules into plain steps, and CEKit isn't needed.

1. **fetch stage** (`chainguard-base` with apk):
   - fetch the module sources by commit;
   - verify and unpack Artemis to `/opt/amq`;
   - download the sha256-pinned artefacts;
   - copy in the module scripts;
   - set the same owners and modes as upstream.
2. **runtime stage** (`chainguard-base`):
   - `apk add` the pinned packages;
   - add the `jboss` user and group;
   - make `/etc/passwd` group-writable, as upstream does;
   - remove `apk-tools`, `wolfi-base` and `wolfi-keys`;
   - copy in `/rootfs`.

A shell is required at runtime: `launch.sh`, `readinessProbe.sh` and `drain.sh` are bash scripts, and the operator starts the broker through `/bin/bash -c`. `/bin/sh` is bash (`bash-binsh`), as on UBI, because upstream's `#!/bin/sh` scripts use bash syntax (`[[ ]]`, `${!var}`, `BASH_REMATCH`). The runtime tools upstream relies on are all Wolfi packages: jq, xmlstarlet, procps, bind-tools, hostname, GNU sed, grep and coreutils, curl, libapr and libaio.

## Build and test

```sh
make build IMAGE=activemq-artemis-broker-kubernetes CG_ORG=<org>
make test  IMAGE=activemq-artemis-broker-kubernetes CG_ORG=<org>   # SKIP_PARITY=1 skips the upstream diff
make scan sbom repro IMAGE=activemq-artemis-broker-kubernetes CG_ORG=<org>
```

`test.sh` covers:
- the image contract: user, command, ports, environment, labels, and no package manager;
- a **layout parity** diff against the upstream image: 296 paths with the same type, mode, owner and symlink target, and 248 byte-identical files;
- a standalone broker: producer/consumer, Jolokia through the console, and `readinessProbe.sh`;
- an arbitrary UID run (`1000680000:0`) with the Jolokia JVM agent and the Prometheus metrics plugin.

The run under the operator is in `../activemq-artemis-broker-init/test.sh`.

## Deviations from upstream

| Area | Upstream | Here | Why |
|---|---|---|---|
| Base | UBI 9 `openjdk-17` | `chainguard-base` and Wolfi packages | Chainguard base. `jre` can't be used directly, because a shell and tools are needed at runtime. |
| Java | OpenJDK 17 JDK | OpenJDK 21 JRE | A newer LTS. The broker needs only a JRE, so there's no `jcmd`, `jstack` or `javac`. `JAVA_HOME` is `/usr/lib/jvm/default-jvm`. |
| netty-tcnative | linux x86_64/aarch64, osx and windows jars | linux x86_64 and aarch64 only | The osx and windows natives can't load in a Linux container. |
| UBI/Maven S2I tooling | `/opt/jboss/container/{java,maven,openjdk}`, `/usr/local/s2i/{save-artifacts,usage}`, `~/.m2`, bash dotfiles | not included | These come from the UBI OpenJDK base, not the broker modules. The amq S2I `assemble` and `run` scripts are kept. |
| Environment | includes UBI/Maven variables (`JBOSS_IMAGE_*`, `MAVEN_*`, `USER=default`, `UID`, `GECOS`) | dropped | They describe the UBI base. Every `AMQ_*`, `AB_JOLOKIA_*` and `JBOSS_CONTAINER_*` variable used by the modules is kept. |
| Package manager | `microdnf` present | `apk` removed | Minimal runtime |
| Extra CA | none | Whatever the org's `chainguard-base` carries in `/usr/local/share/ca-certificates/` | Org-level base overlays can add CAs; nothing is added by this Dockerfile |

## Notes

- **Upgrading Artemis.** Upstream 3.0.7 is already on Artemis 2.57.0, the same version as the Chainguard catalogue's `apache-activemq-artemis`. Starting from that image (where your org has it) is a possible alternative; it wasn't evaluated here, so the build doesn't depend on it.
- **CVEs.** The 10 remaining Highs are all in jars that upstream pins: jackson 2.22.1, keycloak 24.0.5, jolokia 2.1.2 and 2.4.3, and guava 33.6.0. They stay, to remain faithful to upstream. The glibc High comes from the pinned base digest, and `make pin` clears it.
- **Refreshing `packages.lock`.** In the base image, run `apk add` with the top-level list from the file's header, then record `apk info -v` minus the base's own packages.
- **No FIPS variant.** Not built; Chainguard's FIPS builders (`go-fips`, FIPS JDK/JRE) are the starting point if one is needed.
