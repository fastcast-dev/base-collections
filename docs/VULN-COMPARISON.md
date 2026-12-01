# Vulnerability comparison: upstream vs Chainguard-based rebuilds

Generated 2026-11-13 with grype 0.119.0 (vulnerability DB built 2026-11-12T06:20:58Z) on linux/arm64. Regenerate with `make report`.

Counts are grype matches (one per vulnerability per package), shown as Critical / High / Medium / Low. Negligible and Unknown are included in totals. "Removed" are vulnerabilities (deduplicated by CVE) found only upstream, "new" are found only in ours, and "shared" are found in both.

| Image | Ours C/H/M/L | Ours total | Upstream C/H/M/L | Upstream total | Reduction | Removed | Shared | New |
|---|---|---|---|---|---|---|---|---|
| [activemq-artemis-broker-init](#activemq-artemis-broker-init) | 0 / 15 / 14 / 2 | 35 | 4 / 120 / 672 / 184 | 984 | 96% | 462 | 25 | 3 |
| [activemq-artemis-broker-kubernetes](#activemq-artemis-broker-kubernetes) | 0 / 14 / 12 / 1 | 31 | 4 / 102 / 489 / 173 | 772 | 96% | 443 | 23 | 1 |
| [activemq-artemis-operator](#activemq-artemis-operator) | 1 / 11 / 0 / 0 | 16 | 3 / 60 / 161 / 88 | 313 | 95% | 199 | 11 | 1 |
| [ejbca-ce](#ejbca-ce) | 13 / 78 / 84 / 2 | 211 | 9 / 153 / 366 / 153 | 681 | 69% | 343 | 58 | 52 |
| [ejbca-cert-manager-issuer](#ejbca-cert-manager-issuer) | 1 / 7 / 2 / 0 | 11 | 1 / 7 / 2 / 0 | 11 | 0% | 0 | 11 | 0 |
| [postgis-cloudnative-pg](#postgis-cloudnative-pg) | 0 / 8 / 2 / 1 | 21 | 33 / 234 / 221 / 69 | 931 | 98% | 396 | 3 | 6 |

**All images:** 325 findings in ours vs 3692 upstream (91% fewer).

## Images compared

| Image | Ours (local build) | Base(s) | Upstream |
|---|---|---|---|
| activemq-artemis-broker-init | `local/activemq-artemis-broker-init:3.0.7` | builder: `cgr.dev/${CG_ORG}/python:3.14.10-dev`<br>runtime (our image): `local/activemq-artemis-broker-kubernetes:3.0.7` | `quay.io/arkmq-org/arkmq-org-broker-init:3.0.7` |
| activemq-artemis-broker-kubernetes | `local/activemq-artemis-broker-kubernetes:3.0.7` | builder: `cgr.dev/${CG_ORG}/chainguard-base:latest`<br>runtime: `cgr.dev/${CG_ORG}/chainguard-base:latest` | `quay.io/arkmq-org/arkmq-org-broker-kubernetes:3.0.7` |
| activemq-artemis-operator | `local/activemq-artemis-operator:2.2.2` | builder: `cgr.dev/${CG_ORG}/go:1.27.3-dev`<br>runtime: `cgr.dev/${CG_ORG}/glibc-dynamic:latest` | `quay.io/arkmq-org/activemq-artemis-operator:2.2.2` |
| ejbca-ce | `local/ejbca-ce:9.6.3` | builder: `cgr.dev/${CG_ORG}/jdk:openjdk-21.0.13.0.3-dev`<br>runtime: `cgr.dev/${CG_ORG}/static:latest` | `keyfactor/ejbca-ce:9.6.3` |
| ejbca-cert-manager-issuer | `local/ejbca-cert-manager-issuer:2.2.2` | builder: `cgr.dev/${CG_ORG}/go:1.27.3-dev`<br>runtime: `cgr.dev/${CG_ORG}/static:latest` | `keyfactor/ejbca-cert-manager-issuer:2.2.2` |
| postgis-cloudnative-pg | `local/postgis-cloudnative-pg:18.6-3.7.0` | builder: `cgr.dev/${CG_ORG}/postgres-cloudnative-pg:18.6-dev`<br>runtime: `cgr.dev/${CG_ORG}/postgres-cloudnative-pg:18.6` | `ghcr.io/cloudnative-pg/postgis:18.6-3.7.0-system-trixie` |

Base digests are in each image's section below and in `images/<name>/versions.env`. Upstream images are scanned for the same platform as ours.

## Reproducing the scans

Each image section has the exact commands, with upstream pinned by digest. In general:

```sh
grype db update && grype version            # note the DB build date; counts move as the DB updates
make build IMAGE=<name> CG_ORG=<org>          # ours must exist locally as local/<name>:<version>
grype docker:local/<name>:<version>
grype --platform linux/arm64 registry:<upstream image>
grype -o json ... | jq '.matches | length'   # match count, as used in this report
make report CG_ORG=<org>                     # rescan every pair and rewrite this file
```

## activemq-artemis-broker-init

| Role | Image |
|---|---|
| Ours (local build) | `local/activemq-artemis-broker-init:3.0.7` (image ID `sha256:0a9329baa3055317bac8634dec6c3af2de143703724db1f816eb05cd92c402b2`) |
| Chainguard base, builder | `cgr.dev/${CG_ORG}/python:3.14.10-dev@sha256:b32755456b5912bc04bd499a9adaf92932a6083749469481bf2429a9324048c1` |
| Base, runtime (our image) | `local/activemq-artemis-broker-kubernetes:3.0.7@sha256:cc1f2ca0cc61c5668bb46b9e39b66eba396288d5b078586d243e98010f30bbcc` |
| Upstream | `quay.io/arkmq-org/arkmq-org-broker-init:3.0.7`<br>index `sha256:7ec8dbf59de644d81795144c031d9e784a1b89b8281d85a3310f80979b143d5d`, linux/arm64 manifest `sha256:a6417303dc4ab76329447901b23f746e190fa71dcb0aab2aee1b7b585d09b939` |

Reproduce these scans by hand:

```sh
grype docker:local/activemq-artemis-broker-init:3.0.7
grype --platform linux/arm64 registry:quay.io/arkmq-org/arkmq-org-broker-init@sha256:7ec8dbf59de644d81795144c031d9e784a1b89b8281d85a3310f80979b143d5d
# the Chainguard base(s) on their own:
grype registry:cgr.dev/${CG_ORG}/python:3.14.10-dev@sha256:b32755456b5912bc04bd499a9adaf92932a6083749469481bf2429a9324048c1
```

| | Critical | High | Medium | Low | Negligible | Unknown | Total | Fix available |
|---|---|---|---|---|---|---|---|---|
| Ours | 0 | 15 | 14 | 2 | 0 | 4 | 35 | 25 |
| Upstream | 4 | 120 | 672 | 184 | 4 | 0 | 984 | 330 |

Unique vulnerabilities by severity (C/H/M/L): removed 2 / 63 / 293 / 103, shared 0 / 10 / 13 / 2, new 0 / 1 / 1 / 0.

### New in ours (3)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| High | CVE-2026-119170 | python-3.14 3.14.10_git20261111-r0 (apk) | - |
| Medium | CVE-2025-15367 | python-3.14 3.14.10_git20261111-r0 (apk) | - |
| Unknown | GHSA-8rvm-662m-jvqv | glibc-2.44 2.44-r14 (apk)<br>glibc-2.44-locale-posix 2.44-r14 (apk)<br>ld-linux-2.44 2.44-r14 (apk)<br>libcrypt1-2.44 2.44-r14 (apk) | 2.44-r16 |

### Shared (25)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| High | CVE-2024-10039 (GHSA-93ww-43rr-79v3) | keycloak-core 24.0.5 (java-archive) | 26.0.6 |
| High | CVE-2026-102554 (GHSA-xxph-c9ww-hj94) | guava 33.6.0-jre (java-archive) | 33.7.2 |
| High | CVE-2026-2603 (GHSA-x4p7-7chp-64hq) | keycloak-server-spi-private 24.0.5 (java-archive) | 26.5.5 |
| High | CVE-2026-68497 (GHSA-q4xh-88c3-wmh7) | jackson-databind 2.22.1 (java-archive) | 2.22.2 |
| High | CVE-2026-84218 (GHSA-c9ff-59g8-m36q) | jolokia-service-jsr160 2.1.2 (java-archive)<br>jolokia-service-jsr160 2.4.3 (java-archive) | 2.6.2 |
| High | CVE-2026-84243 | glibc-2.44 2.44-r14 (apk)<br>glibc-2.44-locale-posix 2.44-r14 (apk)<br>ld-linux-2.44 2.44-r14 (apk)<br>libcrypt1-2.44 2.44-r14 (apk) | 2.44-r16 |
| High | CVE-2026-89407 (GHSA-p6pp-m3f8-5c89) | jackson-core 2.22.1 (java-archive) | 2.22.3 |
| High | CVE-2026-89425 (GHSA-7hhh-6rmp-j9qf) | jackson-core 2.22.1 (java-archive) | 2.22.3 |
| High | CVE-2026-91776 (GHSA-wv8q-qhhj-9h54) | jackson-databind 2.22.1 (java-archive) | 2.22.3 |
| High | CVE-2026-91777 (GHSA-cxp5-3px4-pw24) | jackson-databind 2.22.1 (java-archive) | 2.22.3 |
| Medium | CVE-2024-7260 (GHSA-g4gc-rh26-m3p5) | keycloak-core 24.0.5 (java-archive) | 24.0.7 |
| Medium | CVE-2024-7318 (GHSA-xmmm-jw76-q7vg) | keycloak-core 24.0.5 (java-archive) | 24.0.7 |
| Medium | CVE-2026-0871 (GHSA-v4jw-m6rm-399h) | keycloak-server-spi-private 24.0.5 (java-archive) | 26.5.2 |
| Medium | CVE-2026-116566 | python-3.14 3.14.10_git20261111-r0 (apk) | - |
| Medium | CVE-2026-1180 (GHSA-7vw6-5q2f-7w5r) | keycloak-adapter-core 24.0.5 (java-archive) | - |
| Medium | CVE-2026-19032 (GHSA-wjgm-6hv5-3cvf) | jackson-databind 2.22.1 (java-archive) | 2.22.2 |
| Medium | CVE-2026-3190 (GHSA-q35r-vvhv-vx5h) | keycloak-server-spi-private 24.0.5 (java-archive) | 26.5.6 |
| Medium | CVE-2026-83557 (GHSA-gx83-3vf8-gh7j) | jackson-databind 2.22.1 (java-archive) | 2.22.2 |
| Medium | CVE-2026-90781 | alsa-lib 1.2.16.1-r5 (apk) | - |
| Medium | CVE-2026-96674 | alsa-lib 1.2.16.1-r5 (apk) | - |
| Medium | CVE-2026-96675 | alsa-lib 1.2.16.1-r5 (apk) | - |
| Medium | CVE-2026-9704 (GHSA-rr5q-3xwr-f323) | keycloak-server-spi-private 24.0.5 (java-archive) | 26.6.3 |
| Medium | CVE-2026-9791 (GHSA-4q93-v92x-p89f) | keycloak-server-spi-private 24.0.5 (java-archive) | - |
| Low | CVE-2024-4028 (GHSA-q4xq-445g-g6ch) | keycloak-core 24.0.5 (java-archive) | - |
| Low | CVE-2026-103995 | python-3.14 3.14.10_git20261111-r0 (apk) | - |

<details><summary>Removed Critical/High (65 of 462 removed)</summary>

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Critical | CVE-2026-114406 | ca-certificates 2025.2.80_v9.0.305-91.el9 (rpm) | 0:2026.2.92_v9.0.319-90.3.el9_8 |
| Critical | CVE-2026-91403 | java-17-openjdk 1:17.0.20.1.1-1.2.el9 (rpm)<br>java-17-openjdk-devel 1:17.0.20.1.1-1.2.el9 (rpm)<br>java-17-openjdk-headless 1:17.0.20.1.1-1.2.el9 (rpm) | - |
| High | CVE-2026-103111 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 0:10.40-7.el9_8 |
| High | CVE-2026-105437 | git 2.52.0-1.el9 (rpm)<br>git-core 2.52.0-1.el9 (rpm)<br>git-core-doc 2.52.0-1.el9 (rpm)<br>perl-Git 2.52.0-1.el9 (rpm) | - |
| High | CVE-2026-106583 | openssh 9.9p1-9.el9_8 (rpm)<br>openssh-clients 9.9p1-9.el9_8 (rpm) | - |
| High | CVE-2026-107364 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-109089 | libXi 1.7.10-8.el9 (rpm) | 0:1.7.10-8.el9_8.3 |
| High | CVE-2026-109090 | libXi 1.7.10-8.el9 (rpm) | 0:1.7.10-8.el9_8.3 |
| High | CVE-2026-111497 | libbrotli 1.0.9-9.el9_7 (rpm) | 0:1.0.9-10.el9_8.1 |
| High | CVE-2026-111760 | git 2.52.0-1.el9 (rpm)<br>git-core 2.52.0-1.el9 (rpm)<br>git-core-doc 2.52.0-1.el9 (rpm)<br>perl-Git 2.52.0-1.el9 (rpm) | - |
| High | CVE-2026-112315 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112316 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112317 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112318 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112319 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112320 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112321 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112322 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112323 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-115506 | expat 2.5.0-6.el9_8.3 (rpm) | - |
| High | CVE-2026-118380 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-119079 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-119373 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119374 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119379 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119586 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119741 | rsync 3.2.7-1.el9_8 (rpm) | - |
| High | CVE-2026-120194 | json-glib 1.6.6-1.el9 (rpm) | - |
| High | CVE-2026-19445 | python3 3.9.25-7.el9_8.3 (rpm)<br>python3-libs 3.9.25-7.el9_8.3 (rpm) | 0:3.9.25-7.el9_8.6 |
| High | CVE-2026-19553 | python3 3.9.25-7.el9_8.3 (rpm)<br>python3-libs 3.9.25-7.el9_8.3 (rpm) | 0:3.9.25-7.el9_8.6 |
| High | CVE-2026-19630 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.50-12.el9_9.1 |
| High | CVE-2026-19666 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.23-40.el9_8.10 |
| High | CVE-2026-19667 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.23-40.el9_8.10 |
| High | CVE-2026-53613 | libblkid 2.37.4-25.el9 (rpm)<br>libfdisk 2.37.4-25.el9 (rpm)<br>libmount 2.37.4-25.el9 (rpm)<br>libsmartcols 2.37.4-25.el9 (rpm)<br>libuuid 2.37.4-25.el9 (rpm)<br>util-linux 2.37.4-25.el9 (rpm)<br>util-linux-core 2.37.4-25.el9 (rpm) | 0:2.37.4-28.el9_9 |
| High | CVE-2026-53615 | libblkid 2.37.4-25.el9 (rpm)<br>libfdisk 2.37.4-25.el9 (rpm)<br>libmount 2.37.4-25.el9 (rpm)<br>libsmartcols 2.37.4-25.el9 (rpm)<br>libuuid 2.37.4-25.el9 (rpm)<br>util-linux 2.37.4-25.el9 (rpm)<br>util-linux-core 2.37.4-25.el9 (rpm) | 0:2.37.4-28.el9_9.1 |
| High | CVE-2026-57585 | python3-pip-wheel 21.3.1-2.el9_8 (rpm) | - |
| High | CVE-2026-59999 | openssh 9.9p1-9.el9_8 (rpm)<br>openssh-clients 9.9p1-9.el9_8 (rpm) | 0:9.9p1-11.el9_8 |
| High | CVE-2026-63382 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-63383 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-63384 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-63385 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-63387 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-63388 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-66046 | expat 2.5.0-6.el9_8.3 (rpm) | 0:2.5.0-6.el9_8.5 |
| High | CVE-2026-71199 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-71200 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-74860 | libxml2 2.9.13-14.el9_8.4 (rpm) | 0:2.9.13-14.el9_8.5 |
| High | CVE-2026-76641 | expat 2.5.0-6.el9_8.3 (rpm) | - |
| High | CVE-2026-77185 | maven-wagon 3.5.3-17.module+el9.8.0+24097+2b12e1e0 (rpm) | - |
| High | CVE-2026-77214 | expat 2.5.0-6.el9_8.3 (rpm) | 0:2.5.0-6.el9_8.7 |
| High | CVE-2026-80274 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.23-40.el9_8.10 |
| High | CVE-2026-8458 | curl-minimal 7.76.1-40.el9_8.5 (rpm)<br>libcurl-minimal 7.76.1-40.el9_8.5 (rpm) | 0:7.76.1-40.el9_8.7 |
| High | CVE-2026-84782 | openssl 1:3.5.8-1.el9_8 (rpm)<br>openssl-libs 1:3.5.8-1.el9_8 (rpm) | 1:3.5.8-2.el9_8 |
| High | CVE-2026-86140 | libxml2 2.9.13-14.el9_8.4 (rpm) | 0:2.9.13-14.el9_8.5 |
| High | CVE-2026-86145 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 0:10.40-7.el9_8 |
| High | CVE-2026-88806 | libX11 1.8.12-1.el9 (rpm)<br>libX11-common 1.8.12-1.el9 (rpm) | 0:1.8.12-1.el9_8.1 |
| High | CVE-2026-88807 | libXrender 0.9.10-16.el9_8.1 (rpm) | 0:0.9.10-16.el9_8.2 |
| High | CVE-2026-89161 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 0:10.40-7.el9_8 |
| High | CVE-2026-8927 | curl-minimal 7.76.1-40.el9_8.5 (rpm)<br>libcurl-minimal 7.76.1-40.el9_8.5 (rpm) | 0:7.76.1-40.el9_8.7 |
| High | CVE-2026-91415 | java-17-openjdk 1:17.0.20.1.1-1.2.el9 (rpm)<br>java-17-openjdk-devel 1:17.0.20.1.1-1.2.el9 (rpm)<br>java-17-openjdk-headless 1:17.0.20.1.1-1.2.el9 (rpm) | 1:17.0.21.0.9-2.2.el9 |
| High | CVE-2026-93990 | expat 2.5.0-6.el9_8.3 (rpm) | 0:2.5.0-6.el9_8.5 |
| High | CVE-2026-94286 | libXtst 1.2.3-16.el9 (rpm) | 0:1.2.3-16.el9_8.1 |
| High | CVE-2026-94300 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.50-12.el9_9.1 |
| High | CVE-2026-96888 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.50-12.el9_9.1 |
| High | CVE-2026-97313 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.50-12.el9_9.1 |

</details>

## activemq-artemis-broker-kubernetes

| Role | Image |
|---|---|
| Ours (local build) | `local/activemq-artemis-broker-kubernetes:3.0.7` (image ID `sha256:a98f487d7bfa9f57e234cb931db65f0b09c28b15cfc9f5a02504b75703da9d16`) |
| Chainguard base, builder | `cgr.dev/${CG_ORG}/chainguard-base:latest@sha256:12a946d39963ed9d60116204f5f4fc681acaa57785e8c5b076ec77c541d1234a` |
| Chainguard base, runtime | `cgr.dev/${CG_ORG}/chainguard-base:latest@sha256:12a946d39963ed9d60116204f5f4fc681acaa57785e8c5b076ec77c541d1234a` |
| Upstream | `quay.io/arkmq-org/arkmq-org-broker-kubernetes:3.0.7`<br>index `sha256:e42956655870701a804110f26f87dc0670a26296579ca3b10c6e76869b645f39`, linux/arm64 manifest `sha256:ed196bf0f4ba7df31bd9f9bceeef1b55ee2f79f3bf9516254f7b650c1acc44b7` |

Reproduce these scans by hand:

```sh
grype docker:local/activemq-artemis-broker-kubernetes:3.0.7
grype --platform linux/arm64 registry:quay.io/arkmq-org/arkmq-org-broker-kubernetes@sha256:e42956655870701a804110f26f87dc0670a26296579ca3b10c6e76869b645f39
# the Chainguard base(s) on their own:
grype registry:cgr.dev/${CG_ORG}/chainguard-base:latest@sha256:12a946d39963ed9d60116204f5f4fc681acaa57785e8c5b076ec77c541d1234a
```

| | Critical | High | Medium | Low | Negligible | Unknown | Total | Fix available |
|---|---|---|---|---|---|---|---|---|
| Ours | 0 | 14 | 12 | 1 | 0 | 4 | 31 | 25 |
| Upstream | 4 | 102 | 489 | 173 | 4 | 0 | 772 | 299 |

Unique vulnerabilities by severity (C/H/M/L): removed 2 / 60 / 274 / 106, shared 0 / 10 / 12 / 1, new 0 / 0 / 0 / 0.

### New in ours (1)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Unknown | GHSA-8rvm-662m-jvqv | glibc-2.44 2.44-r14 (apk)<br>glibc-2.44-locale-posix 2.44-r14 (apk)<br>ld-linux-2.44 2.44-r14 (apk)<br>libcrypt1-2.44 2.44-r14 (apk) | 2.44-r16 |

### Shared (23)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| High | CVE-2024-10039 (GHSA-93ww-43rr-79v3) | keycloak-core 24.0.5 (java-archive) | 26.0.6 |
| High | CVE-2026-102554 (GHSA-xxph-c9ww-hj94) | guava 33.6.0-jre (java-archive) | 33.7.2 |
| High | CVE-2026-2603 (GHSA-x4p7-7chp-64hq) | keycloak-server-spi-private 24.0.5 (java-archive) | 26.5.5 |
| High | CVE-2026-68497 (GHSA-q4xh-88c3-wmh7) | jackson-databind 2.22.1 (java-archive) | 2.22.2 |
| High | CVE-2026-84218 (GHSA-c9ff-59g8-m36q) | jolokia-service-jsr160 2.1.2 (java-archive)<br>jolokia-service-jsr160 2.4.3 (java-archive) | 2.6.2 |
| High | CVE-2026-84243 | glibc-2.44 2.44-r14 (apk)<br>glibc-2.44-locale-posix 2.44-r14 (apk)<br>ld-linux-2.44 2.44-r14 (apk)<br>libcrypt1-2.44 2.44-r14 (apk) | 2.44-r16 |
| High | CVE-2026-89407 (GHSA-p6pp-m3f8-5c89) | jackson-core 2.22.1 (java-archive) | 2.22.3 |
| High | CVE-2026-89425 (GHSA-7hhh-6rmp-j9qf) | jackson-core 2.22.1 (java-archive) | 2.22.3 |
| High | CVE-2026-91776 (GHSA-wv8q-qhhj-9h54) | jackson-databind 2.22.1 (java-archive) | 2.22.3 |
| High | CVE-2026-91777 (GHSA-cxp5-3px4-pw24) | jackson-databind 2.22.1 (java-archive) | 2.22.3 |
| Medium | CVE-2024-7260 (GHSA-g4gc-rh26-m3p5) | keycloak-core 24.0.5 (java-archive) | 24.0.7 |
| Medium | CVE-2024-7318 (GHSA-xmmm-jw76-q7vg) | keycloak-core 24.0.5 (java-archive) | 24.0.7 |
| Medium | CVE-2026-0871 (GHSA-v4jw-m6rm-399h) | keycloak-server-spi-private 24.0.5 (java-archive) | 26.5.2 |
| Medium | CVE-2026-1180 (GHSA-7vw6-5q2f-7w5r) | keycloak-adapter-core 24.0.5 (java-archive) | - |
| Medium | CVE-2026-19032 (GHSA-wjgm-6hv5-3cvf) | jackson-databind 2.22.1 (java-archive) | 2.22.2 |
| Medium | CVE-2026-3190 (GHSA-q35r-vvhv-vx5h) | keycloak-server-spi-private 24.0.5 (java-archive) | 26.5.6 |
| Medium | CVE-2026-83557 (GHSA-gx83-3vf8-gh7j) | jackson-databind 2.22.1 (java-archive) | 2.22.2 |
| Medium | CVE-2026-90781 | alsa-lib 1.2.16.1-r5 (apk) | - |
| Medium | CVE-2026-96674 | alsa-lib 1.2.16.1-r5 (apk) | - |
| Medium | CVE-2026-96675 | alsa-lib 1.2.16.1-r5 (apk) | - |
| Medium | CVE-2026-9704 (GHSA-rr5q-3xwr-f323) | keycloak-server-spi-private 24.0.5 (java-archive) | 26.6.3 |
| Medium | CVE-2026-9791 (GHSA-4q93-v92x-p89f) | keycloak-server-spi-private 24.0.5 (java-archive) | - |
| Low | CVE-2024-4028 (GHSA-q4xq-445g-g6ch) | keycloak-core 24.0.5 (java-archive) | - |

<details><summary>Removed Critical/High (62 of 443 removed)</summary>

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Critical | CVE-2026-114406 | ca-certificates 2025.2.80_v9.0.305-91.el9 (rpm) | 0:2026.2.92_v9.0.319-90.3.el9_8 |
| Critical | CVE-2026-91403 | java-17-openjdk 1:17.0.20.1.1-1.2.el9 (rpm)<br>java-17-openjdk-devel 1:17.0.20.1.1-1.2.el9 (rpm)<br>java-17-openjdk-headless 1:17.0.20.1.1-1.2.el9 (rpm) | - |
| High | CVE-2026-103111 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 0:10.40-7.el9_8 |
| High | CVE-2026-107364 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-109089 | libXi 1.7.10-8.el9 (rpm) | 0:1.7.10-8.el9_8.3 |
| High | CVE-2026-109090 | libXi 1.7.10-8.el9 (rpm) | 0:1.7.10-8.el9_8.3 |
| High | CVE-2026-111497 | libbrotli 1.0.9-9.el9_7 (rpm) | 0:1.0.9-10.el9_8.1 |
| High | CVE-2026-112315 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112316 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112317 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112318 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112319 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112320 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112321 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112322 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112323 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-115506 | expat 2.5.0-6.el9_8.3 (rpm) | - |
| High | CVE-2026-118380 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-119079 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-119373 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119374 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119379 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119586 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119741 | rsync 3.2.7-1.el9_8 (rpm) | - |
| High | CVE-2026-120194 | json-glib 1.6.6-1.el9 (rpm) | - |
| High | CVE-2026-14456 | openssl-libs 1:3.5.5-6.el9_8 (rpm) | 1:3.5.8-1.el9_8 |
| High | CVE-2026-19445 | python3 3.9.25-7.el9_8.3 (rpm)<br>python3-libs 3.9.25-7.el9_8.3 (rpm) | 0:3.9.25-7.el9_8.6 |
| High | CVE-2026-19553 | python3 3.9.25-7.el9_8.3 (rpm)<br>python3-libs 3.9.25-7.el9_8.3 (rpm) | 0:3.9.25-7.el9_8.6 |
| High | CVE-2026-19630 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.50-12.el9_9.1 |
| High | CVE-2026-19666 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.23-40.el9_8.10 |
| High | CVE-2026-19667 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.23-40.el9_8.10 |
| High | CVE-2026-53613 | libblkid 2.37.4-25.el9 (rpm)<br>libmount 2.37.4-25.el9 (rpm)<br>libsmartcols 2.37.4-25.el9 (rpm)<br>libuuid 2.37.4-25.el9 (rpm) | 0:2.37.4-28.el9_9 |
| High | CVE-2026-53615 | libblkid 2.37.4-25.el9 (rpm)<br>libmount 2.37.4-25.el9 (rpm)<br>libsmartcols 2.37.4-25.el9 (rpm)<br>libuuid 2.37.4-25.el9 (rpm) | 0:2.37.4-28.el9_9.1 |
| High | CVE-2026-57585 | python3-pip-wheel 21.3.1-2.el9_8 (rpm) | - |
| High | CVE-2026-63382 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-63383 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-63384 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-63385 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-63387 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-63388 | libevent 2.1.12-8.el9_4 (rpm) | 0:2.1.13-1.el9_8 |
| High | CVE-2026-66046 | expat 2.5.0-6.el9_8.3 (rpm) | 0:2.5.0-6.el9_8.5 |
| High | CVE-2026-71199 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-71200 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-74860 | libxml2 2.9.13-14.el9_8.4 (rpm) | 0:2.9.13-14.el9_8.5 |
| High | CVE-2026-76641 | expat 2.5.0-6.el9_8.3 (rpm) | - |
| High | CVE-2026-77185 | maven-wagon 3.5.3-17.module+el9.8.0+24097+2b12e1e0 (rpm) | - |
| High | CVE-2026-77214 | expat 2.5.0-6.el9_8.3 (rpm) | 0:2.5.0-6.el9_8.7 |
| High | CVE-2026-80274 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.23-40.el9_8.10 |
| High | CVE-2026-8458 | curl-minimal 7.76.1-40.el9_8.5 (rpm)<br>libcurl-minimal 7.76.1-40.el9_8.5 (rpm) | 0:7.76.1-40.el9_8.7 |
| High | CVE-2026-84782 | openssl-libs 1:3.5.5-6.el9_8 (rpm) | 1:3.5.8-2.el9_8 |
| High | CVE-2026-86140 | libxml2 2.9.13-14.el9_8.4 (rpm) | 0:2.9.13-14.el9_8.5 |
| High | CVE-2026-86145 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 0:10.40-7.el9_8 |
| High | CVE-2026-88806 | libX11 1.8.12-1.el9 (rpm)<br>libX11-common 1.8.12-1.el9 (rpm) | 0:1.8.12-1.el9_8.1 |
| High | CVE-2026-88807 | libXrender 0.9.10-16.el9_8.1 (rpm) | 0:0.9.10-16.el9_8.2 |
| High | CVE-2026-89161 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 0:10.40-7.el9_8 |
| High | CVE-2026-8927 | curl-minimal 7.76.1-40.el9_8.5 (rpm)<br>libcurl-minimal 7.76.1-40.el9_8.5 (rpm) | 0:7.76.1-40.el9_8.7 |
| High | CVE-2026-91415 | java-17-openjdk 1:17.0.20.1.1-1.2.el9 (rpm)<br>java-17-openjdk-devel 1:17.0.20.1.1-1.2.el9 (rpm)<br>java-17-openjdk-headless 1:17.0.20.1.1-1.2.el9 (rpm) | 1:17.0.21.0.9-2.2.el9 |
| High | CVE-2026-93990 | expat 2.5.0-6.el9_8.3 (rpm) | 0:2.5.0-6.el9_8.5 |
| High | CVE-2026-94286 | libXtst 1.2.3-16.el9 (rpm) | 0:1.2.3-16.el9_8.1 |
| High | CVE-2026-94300 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.50-12.el9_9.1 |
| High | CVE-2026-96888 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.50-12.el9_9.1 |
| High | CVE-2026-97313 | bind-libs 32:9.16.23-40.el9_8.9 (rpm)<br>bind-license 32:9.16.23-40.el9_8.9 (rpm)<br>bind-utils 32:9.16.23-40.el9_8.9 (rpm) | 32:9.16.50-12.el9_9.1 |

</details>

## activemq-artemis-operator

| Role | Image |
|---|---|
| Ours (local build) | `local/activemq-artemis-operator:2.2.2` (image ID `sha256:2e0ce60339683758eda6afd48ae8cd88111a4380b3992423a1ca27f72b9c1ae1`) |
| Chainguard base, builder | `cgr.dev/${CG_ORG}/go:1.27.3-dev@sha256:9e1aaac1527b24ee6d4f6442b4c32371177ebedcfb065b3f883166a686e294d5` |
| Chainguard base, runtime | `cgr.dev/${CG_ORG}/glibc-dynamic:latest@sha256:c387230a56c597da10d704221edcee29e9815b8597a7f8cf9010c5ad81194333` |
| Upstream | `quay.io/arkmq-org/activemq-artemis-operator:2.2.2`<br>index `sha256:399b99cfe1692a1bd4b5761d8c10491b769b3a2a037dc85119724cbd12e8176c`, linux/arm64 manifest `sha256:d6aed2b132ab182ca73a547df83f3ead2c674fb38797140f9dca42d87e53e49b` |

Reproduce these scans by hand:

```sh
grype docker:local/activemq-artemis-operator:2.2.2
grype --platform linux/arm64 registry:quay.io/arkmq-org/activemq-artemis-operator@sha256:399b99cfe1692a1bd4b5761d8c10491b769b3a2a037dc85119724cbd12e8176c
# the Chainguard base(s) on their own:
grype registry:cgr.dev/${CG_ORG}/go:1.27.3-dev@sha256:9e1aaac1527b24ee6d4f6442b4c32371177ebedcfb065b3f883166a686e294d5
grype registry:cgr.dev/${CG_ORG}/glibc-dynamic:latest@sha256:c387230a56c597da10d704221edcee29e9815b8597a7f8cf9010c5ad81194333
```

| | Critical | High | Medium | Low | Negligible | Unknown | Total | Fix available |
|---|---|---|---|---|---|---|---|---|
| Ours | 1 | 11 | 0 | 0 | 0 | 4 | 16 | 16 |
| Upstream | 3 | 60 | 161 | 88 | 0 | 1 | 313 | 123 |

Unique vulnerabilities by severity (C/H/M/L): removed 1 / 37 / 100 / 61, shared 1 / 9 / 0 / 0, new 0 / 0 / 0 / 0.

### New in ours (1)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Unknown | GHSA-8rvm-662m-jvqv | glibc-2.44 2.44-r15 (apk)<br>glibc-2.44-locale-posix 2.44-r15 (apk)<br>ld-linux-2.44 2.44-r15 (apk) | 2.44-r16 |

### Shared (11)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Critical | CVE-2026-78663 (GO-2026-6612) | golang.org/x/net v0.48.0 (go-module) | 0.60.0 |
| High | CVE-2026-33814 (GO-2026-4918) | golang.org/x/net v0.48.0 (go-module) | 0.53.0 |
| High | CVE-2026-39821 (GO-2026-5026) | golang.org/x/net v0.48.0 (go-module) | 0.55.0 |
| High | CVE-2026-46600 (GO-2026-5942) | golang.org/x/net v0.48.0 (go-module) | 0.56.0 |
| High | CVE-2026-56852 (GO-2026-5970) | golang.org/x/text v0.33.0 (go-module) | 0.39.0 |
| High | CVE-2026-78659 (GO-2026-6603) | golang.org/x/net v0.48.0 (go-module) | 0.60.0 |
| High | CVE-2026-78660 (GO-2026-6610) | golang.org/x/net v0.48.0 (go-module) | 0.60.0 |
| High | CVE-2026-78669 (GO-2026-6611) | golang.org/x/net v0.48.0 (go-module) | 0.60.0 |
| High | CVE-2026-84243 | glibc-2.44 2.44-r15 (apk)<br>glibc-2.44-locale-posix 2.44-r15 (apk)<br>ld-linux-2.44 2.44-r15 (apk) | 2.44-r16 |
| High | CVE-2026-97032 (GO-2026-6617) | golang.org/x/net v0.48.0 (go-module) | 0.60.0 |
| Unknown | CVE-2026-97054 (GO-2026-6859) | stdlib go1.27.3 (go-module) | 1.26.11, 1.27.4 |

<details><summary>Removed Critical/High (38 of 199 removed)</summary>

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Critical | CVE-2026-114406 | ca-certificates 2025.2.80_v9.0.305-91.el9 (rpm) | 0:2026.2.92_v9.0.319-90.3.el9_8 |
| High | CVE-2026-103111 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 0:10.40-7.el9_8 |
| High | CVE-2026-107364 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112315 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112316 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112317 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112318 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112319 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112320 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112321 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112322 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-112323 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-118380 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-119079 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-119373 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119374 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119379 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-119586 | sqlite-libs 3.34.1-11.el9_8 (rpm) | - |
| High | CVE-2026-120194 | json-glib 1.6.6-1.el9 (rpm) | - |
| High | CVE-2026-27145 (GO-2026-5037) | stdlib go1.25.9 (go-module) | 1.25.11, 1.26.4 |
| High | CVE-2026-33811 (GO-2026-4981) | stdlib go1.25.9 (go-module) | 1.25.10, 1.26.3 |
| High | CVE-2026-33818 (GO-2026-5972) | stdlib go1.25.9 (go-module) | 1.25.13, 1.26.6, 1.27.0-rc.3 |
| High | CVE-2026-39836 (GO-2026-4971) | stdlib go1.25.9 (go-module) | 1.25.10, 1.26.3 |
| High | CVE-2026-42504 (GO-2026-5038) | stdlib go1.25.9 (go-module) | 1.25.11, 1.26.4 |
| High | CVE-2026-53613 | libblkid 2.37.4-25.el9 (rpm)<br>libmount 2.37.4-25.el9 (rpm)<br>libsmartcols 2.37.4-25.el9 (rpm)<br>libuuid 2.37.4-25.el9 (rpm) | 0:2.37.4-28.el9_9 |
| High | CVE-2026-53615 | libblkid 2.37.4-25.el9 (rpm)<br>libmount 2.37.4-25.el9 (rpm)<br>libsmartcols 2.37.4-25.el9 (rpm)<br>libuuid 2.37.4-25.el9 (rpm) | 0:2.37.4-28.el9_9.1 |
| High | CVE-2026-56853 (GO-2026-6089) | stdlib go1.25.9 (go-module) | 1.25.13, 1.26.6, 1.27.0-rc.3 |
| High | CVE-2026-56859 (GO-2026-6088) | stdlib go1.25.9 (go-module) | 1.25.13, 1.26.6, 1.27.0-rc.3 |
| High | CVE-2026-56862 (GO-2026-6090) | stdlib go1.25.9 (go-module) | 1.25.13, 1.26.6, 1.27.0-rc.3 |
| High | CVE-2026-56866 (GO-2026-6605) | stdlib go1.25.9 (go-module) | 1.26.9, 1.27.2 |
| High | CVE-2026-71199 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-71200 | krb5-libs 1.21.1-10.el9_8 (rpm) | - |
| High | CVE-2026-84782 | openssl-libs 1:3.5.8-1.el9_8 (rpm) | 1:3.5.8-2.el9_8 |
| High | CVE-2026-86145 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 0:10.40-7.el9_8 |
| High | CVE-2026-89161 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 0:10.40-7.el9_8 |
| High | CVE-2026-94439 (GO-2026-6613) | stdlib go1.25.9 (go-module) | 1.26.9, 1.27.2 |
| High | CVE-2026-94440 (GO-2026-6608) | stdlib go1.25.9 (go-module) | 1.26.9, 1.27.2 |
| High | CVE-2026-97031 (GO-2026-6607) | stdlib go1.25.9 (go-module) | 1.26.9, 1.27.2 |

</details>

## ejbca-ce

| Role | Image |
|---|---|
| Ours (local build) | `local/ejbca-ce:9.6.3` (image ID `sha256:bc1f4da063bcec87f6d282e047d2e52ba74abc1c584e463793e7b421afcfe7d2`) |
| Chainguard base, builder | `cgr.dev/${CG_ORG}/jdk:openjdk-21.0.13.0.3-dev@sha256:eeb8cb24ea599435823f8ff0292c48c733cb308473d820d185c920a0e847d7e0` |
| Chainguard base, runtime | `cgr.dev/${CG_ORG}/static:latest@sha256:0e1f59d87679ec544314c8cb7b8816271534ae1fe814539b172917dc0c0e94ae` |
| Upstream | `keyfactor/ejbca-ce:9.6.3`<br>index `sha256:ef574ed81c1e2bb335902f1097b09f9408fe32f2c3abbccfe80999d1c9b50164`, linux/arm64 manifest `sha256:7577a12c56731d89e65c6d21e9126724b65b8f7d2b6637d4f9c6338d467a7d63` |

Reproduce these scans by hand:

```sh
grype docker:local/ejbca-ce:9.6.3
grype --platform linux/arm64 registry:keyfactor/ejbca-ce@sha256:ef574ed81c1e2bb335902f1097b09f9408fe32f2c3abbccfe80999d1c9b50164
# the Chainguard base(s) on their own:
grype registry:cgr.dev/${CG_ORG}/jdk:openjdk-21.0.13.0.3-dev@sha256:eeb8cb24ea599435823f8ff0292c48c733cb308473d820d185c920a0e847d7e0
grype registry:cgr.dev/${CG_ORG}/static:latest@sha256:0e1f59d87679ec544314c8cb7b8816271534ae1fe814539b172917dc0c0e94ae
```

| | Critical | High | Medium | Low | Negligible | Unknown | Total | Fix available |
|---|---|---|---|---|---|---|---|---|
| Ours | 13 | 78 | 84 | 2 | 0 | 34 | 211 | 204 |
| Upstream | 9 | 153 | 366 | 153 | 0 | 0 | 681 | 472 |

Unique vulnerabilities by severity (C/H/M/L): removed 2 / 61 / 187 / 93, shared 5 / 24 / 29 / 0, new 1 / 7 / 10 / 1.

### New in ours (52)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Critical | CVE-2026-27446 (GHSA-fw88-pf9m-p947) | artemis-server 2.44.0 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r0 |
| High | CVE-2026-106451 (GHSA-mcr4-qmvw-px4g) | lz4-java 1.10.2 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 1.11.4, 41.0.1-r6 |
| High | CVE-2026-108106 (GHSA-q233-g92q-qxp6) | snappy-java 1.1.10.5 (java-archive) | 1.1.10.9 |
| High | CVE-2026-35554 (GHSA-5qcv-4rpc-jp93) | kafka-clients 3.9.1 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 3.9.2, 40.0.0-r0 |
| High | CVE-2026-40983 (GHSA-w737-wx49-qj23) | micrometer-core 1.15.7 (java-archive) | 1.15.12 |
| High | CVE-2026-40984 (GHSA-g3pr-3p32-fp23) | micrometer-core 1.15.7 (java-archive) | 1.15.12 |
| High | CVE-2026-66274 (GHSA-p2gc-fm5w-94jj) | proton-j 0.34.1 (java-archive) | 0.35.0 |
| High | CVE-2026-93451 (GHSA-gwq9-9ffj-mvrv) | snappy-java 1.1.10.5 (java-archive) | 1.1.10.9 |
| Medium | CVE-2026-106450 (GHSA-gm45-99xc-r7wv) | lz4-java 1.10.2 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 1.11.4, 41.0.1-r6 |
| Medium | CVE-2026-106452 (GHSA-4v53-57pg-c464) | lz4-java 1.10.2 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 1.11.2, 41.0.1-r6 |
| Medium | CVE-2026-106453 (GHSA-6cx8-rjf8-pr8g) | lz4-java 1.10.2 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 1.11.2, 41.0.1-r6 |
| Medium | CVE-2026-116590 (GHSA-xqrx-qh46-34m7) | snappy-java 1.1.10.5 (java-archive) | 1.1.10.9 |
| Medium | CVE-2026-33558 (GHSA-wf66-mphr-4c4r) | kafka-clients 3.9.1 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 3.9.2, 40.0.0-r0 |
| Medium | CVE-2026-40914 | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.1-r3 |
| Medium | CVE-2026-59949 (GHSA-xx22-p4ch-683r) | lz4-java 1.10.2 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 1.11.1, 41.0.0-r2 |
| Medium | CVE-2026-90781 | alsa-lib 1.2.16.1-r5 (apk) | - |
| Medium | CVE-2026-96674 | alsa-lib 1.2.16.1-r5 (apk) | - |
| Medium | CVE-2026-96675 | alsa-lib 1.2.16.1-r5 (apk) | - |
| Low | CVE-2026-106449 (GHSA-343h-94h5-c4wr) | lz4-java 1.10.2 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 1.11.4, 41.0.1-r6 |
| Unknown | GHSA-343h-94h5-c4wr | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r6 |
| Unknown | GHSA-3g76-f9xq-8vp6 | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r0 |
| Unknown | GHSA-3qp7-7mw8-wx86 | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r1 |
| Unknown | GHSA-3x3v-w654-m28m | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r0 |
| Unknown | GHSA-4v53-57pg-c464 | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r6 |
| Unknown | GHSA-5jmj-h7xm-6q6v | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.1-r4 |
| Unknown | GHSA-5pvg-856g-cp85 | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r3 |
| Unknown | GHSA-5qcv-4rpc-jp93 | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r0 |
| Unknown | GHSA-5x3r-wrvg-rp6q | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r4 |
| Unknown | GHSA-642r-3gj9-2pj5 | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.0-r1 |
| Unknown | GHSA-676x-f7gg-47vc | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r3 |
| Unknown | GHSA-6cx8-rjf8-pr8g | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r6 |
| Unknown | GHSA-7hhh-6rmp-j9qf | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r5 |
| Unknown | GHSA-8c42-7qj2-3j46 | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.0-r4 |
| Unknown | GHSA-c2gf-v879-257j | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r4 |
| Unknown | GHSA-cxp5-3px4-pw24 | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r4 |
| Unknown | GHSA-fw88-pf9m-p947 | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r0 |
| Unknown | GHSA-gm45-99xc-r7wv | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r6 |
| Unknown | GHSA-gx83-3vf8-gh7j | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r3 |
| Unknown | GHSA-hvcg-qmg6-jm4c | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r6 |
| Unknown | GHSA-mcr4-qmvw-px4g | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r6 |
| Unknown | GHSA-p6pp-m3f8-5c89 | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r5 |
| Unknown | GHSA-q4xh-88c3-wmh7 | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r3 |
| Unknown | GHSA-qv9r-c865-cp47 | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.0-r3 |
| Unknown | GHSA-r7wm-3cxj-wff9 | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.0-r1 |
| Unknown | GHSA-rf99-f9j2-gv3f | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.1-r3 |
| Unknown | GHSA-w573-9ffj-6ff9 | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r5 |
| Unknown | GHSA-wf66-mphr-4c4r | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r0 |
| Unknown | GHSA-wjgm-6hv5-3cvf | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r3 |
| Unknown | GHSA-wv8q-qhhj-9h54 | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.1-r4 |
| Unknown | GHSA-x4gw-5cx5-pgmh | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r1 |
| Unknown | GHSA-xmv7-r254-6q78 | wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r3 |
| Unknown | GHSA-xx22-p4ch-683r | wildfly-openjdk-21 39.0.1-r12 (apk) | 41.0.0-r2 |

### Shared (58)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Critical | CVE-2026-45674 (GHSA-676x-f7gg-47vc) | netty-resolver-dns 4.1.130.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.1.135.Final, 40.0.0-r3 |
| Critical | CVE-2026-47691 (GHSA-5pvg-856g-cp85) | netty-resolver-dns 4.1.130.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.1.135.Final, 40.0.0-r3 |
| Critical | CVE-2026-49875 (GHSA-xw5h-cmh3-8j6j) | cxf-core 4.0.7 (java-archive)<br>cxf-core 4.1.3 (java-archive) | 4.1.7 |
| Critical | CVE-2026-75595 (GHSA-c4c3-7fpv-j4q5) | netty-handler 4.1.130.Final (java-archive) | 4.1.137.Final |
| Critical | CVE-2026-8763 (GHSA-9pwp-9qqc-pr26) | bcprov-jdk18on 1.84 (java-archive) | 1.85 |
| High | CVE-2026-102554 (GHSA-xxph-c9ww-hj94) | guava 33.0.0-jre (java-archive) | 33.7.2 |
| High | CVE-2026-13506 (GHSA-qp49-qgx5-5m26) | bcprov-jdk18on 1.84 (java-archive) | 1.85 |
| High | CVE-2026-28367 (GHSA-3gv6-g396-9v4r) | undertow-core 2.3.23.Final (java-archive) | 2.3.25.Final |
| High | CVE-2026-28368 (GHSA-8v4x-mgvp-p658) | undertow-core 2.3.23.Final (java-archive) | 2.3.25.Final |
| High | CVE-2026-28369 (GHSA-vqqj-9cmv-hx43) | undertow-core 2.3.23.Final (java-archive) | 2.3.25.Final |
| High | CVE-2026-44249 (GHSA-3qp7-7mw8-wx86) | netty-handler 4.1.130.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.1.135.Final, 40.0.0-r1 |
| High | CVE-2026-45416 (GHSA-x4gw-5cx5-pgmh) | netty-handler 4.1.130.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.1.135.Final, 40.0.0-r1 |
| High | CVE-2026-48043 (GHSA-c2gf-v879-257j) | netty-codec-http2 4.1.133.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.1.135.Final, 40.0.0-r4 |
| High | CVE-2026-50010 (GHSA-c653-97m9-rcg9) | netty-handler 4.1.130.Final (java-archive) | 4.1.135.Final |
| High | CVE-2026-50645 (GHSA-ghvc-7hp8-2g2v) | cxf-core 4.0.7 (java-archive)<br>cxf-core 4.1.3 (java-archive) | 4.1.7 |
| High | CVE-2026-54512 (GHSA-j3rv-43j4-c7qm) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive) | 2.21.4 |
| High | CVE-2026-54513 (GHSA-rmj7-2vxq-3g9f) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive) | 2.21.4 |
| High | CVE-2026-55831 (GHSA-6jqx-86gh-f27w) | netty-codec-http 4.1.133.Final (java-archive) | 4.1.136.Final |
| High | CVE-2026-55833 (GHSA-mvh2-crg5-v77c) | netty-codec-http 4.1.133.Final (java-archive) | 4.1.136.Final |
| High | CVE-2026-56745 (GHSA-jppx-w49h-x2qq) | netty-codec-http 4.1.133.Final (java-archive) | 4.1.136.Final |
| High | CVE-2026-56819 (GHSA-93wv-jw9v-4972) | netty-codec-http2 4.1.133.Final (java-archive) | 4.1.136.Final |
| High | CVE-2026-59901 (GHSA-558v-64gr-wgg4) | netty-codec 4.1.133.Final (java-archive) | 4.1.136.Final |
| High | CVE-2026-59903 (GHSA-8c42-7qj2-3j46) | netty-codec-http 4.1.133.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.1.137.Final, 41.0.0-r4 |
| High | CVE-2026-68494 (GHSA-r7wm-3cxj-wff9) | jackson-core 2.21.1 (java-archive)<br>jackson-core 2.21.3 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 2.21.4, 41.0.0-r1 |
| High | CVE-2026-68497 (GHSA-q4xh-88c3-wmh7) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 2.21.6, 41.0.1-r3 |
| High | CVE-2026-89407 (GHSA-p6pp-m3f8-5c89) | jackson-core 2.21.1 (java-archive)<br>jackson-core 2.21.3 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 2.21.7, 41.0.1-r5 |
| High | CVE-2026-89425 (GHSA-7hhh-6rmp-j9qf) | jackson-core 2.21.1 (java-archive)<br>jackson-core 2.21.3 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 2.21.7, 41.0.1-r5 |
| High | CVE-2026-91776 (GHSA-wv8q-qhhj-9h54) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 2.21.7, 41.0.1-r4 |
| High | CVE-2026-91777 (GHSA-cxp5-3px4-pw24) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 2.21.7, 41.0.1-r4 |
| Medium | CVE-2026-19032 (GHSA-wjgm-6hv5-3cvf) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 2.21.6, 41.0.1-r3 |
| Medium | CVE-2026-3260 (GHSA-3x3v-w654-m28m) | undertow-core 2.3.23.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 40.0.0-r0 |
| Medium | CVE-2026-45205 (GHSA-337m-mw94-2v6g) | commons-configuration2 2.13.0 (java-archive) | 2.15.0 |
| Medium | CVE-2026-45536 (GHSA-w573-9ffj-6ff9) | netty-transport-native-epoll 4.1.130.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.1.135.Final, 40.0.0-r5 |
| Medium | CVE-2026-45673 (GHSA-xmv7-r254-6q78) | netty-resolver-dns 4.1.130.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.1.135.Final, 40.0.0-r3 |
| Medium | CVE-2026-47244 (GHSA-5x3r-wrvg-rp6q) | netty-codec-http2 4.1.133.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.1.135.Final, 40.0.0-r4 |
| Medium | CVE-2026-49844 (GHSA-qv9r-c865-cp47) | log4j-api 2.23.1 (java-archive)<br>log4j-api 2.25.4 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 2.25.5, 41.0.0-r3 |
| Medium | CVE-2026-50020 (GHSA-hvcg-qmg6-jm4c) | netty-codec-http 4.1.133.Final (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.1.135.Final, 40.0.0-r6 |
| Medium | CVE-2026-50560 (GHSA-563q-j3cm-6jxm) | netty-codec-http2 4.1.133.Final (java-archive) | 4.1.135.Final |
| Medium | CVE-2026-54514 (GHSA-hgj6-7826-r7m5) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive) | 2.21.4 |
| Medium | CVE-2026-54515 (GHSA-5jmj-h7xm-6q6v) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 2.21.5, 40.0.1-r4 |
| Medium | CVE-2026-54516 (GHSA-9fxm-vc8v-hj55) | jackson-databind 2.21.3 (java-archive) | 2.21.4 |
| Medium | CVE-2026-54517 (GHSA-5hh8-q8hv-fr38) | jackson-databind 2.21.3 (java-archive) | 2.21.4 |
| Medium | CVE-2026-54518 (GHSA-rcqc-6cw3-h962) | jackson-databind 2.21.3 (java-archive) | 2.21.4 |
| Medium | CVE-2026-56746 (GHSA-6cqp-g7gg-8hr5) | netty-codec-http 4.1.133.Final (java-archive) | 4.1.136.Final |
| Medium | CVE-2026-57914 (GHSA-x6vc-x4v4-hjhr) | kerby-asn1 2.1.1 (java-archive) | 2.1.2 |
| Medium | CVE-2026-59171 (GHSA-ghc9-756g-vrcv) | json 20250107 (java-archive) | 20260719 |
| Medium | CVE-2026-59888 (GHSA-3pjw-73gf-8qr5) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive) | 2.21.4 |
| Medium | CVE-2026-59889 (GHSA-5gvw-p9qm-jgwh) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive) | 2.21.5 |
| Medium | CVE-2026-59898 (GHSA-4mp9-239f-g9hg) | netty-codec-http 4.1.133.Final (java-archive) | 4.1.136.Final |
| Medium | CVE-2026-59899 (GHSA-q4f6-jm68-57ww) | netty-codec-http 4.1.133.Final (java-archive) | 4.1.136.Final |
| Medium | CVE-2026-59900 (GHSA-c69g-56f8-xwqj) | netty-codec-http2 4.1.133.Final (java-archive) | 4.1.136.Final |
| Medium | CVE-2026-59921 (GHSA-gcjf-9mgh-3p7g) | netty-codec-http 4.1.133.Final (java-archive) | 4.1.136.Final |
| Medium | CVE-2026-6860 (GHSA-3g76-f9xq-8vp6) | vertx-core 4.5.24 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 4.5.27, 40.0.0-r0 |
| Medium | CVE-2026-73508 (GHSA-mfg7-5gfp-c4w3) | netty-codec-dns 4.1.133.Final (java-archive) | 4.1.136.Final |
| Medium | CVE-2026-75596 (GHSA-fccg-mwvh-qqg4) | netty-handler 4.1.130.Final (java-archive) | 4.1.137.Final |
| Medium | CVE-2026-77310 (GHSA-vvgp-rfg2-7rr6) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive) | 2.21.5 |
| Medium | CVE-2026-83557 (GHSA-gx83-3vf8-gh7j) | jackson-databind 2.20.1 (java-archive)<br>jackson-databind 2.21.3 (java-archive)<br>wildfly-openjdk-21 39.0.1-r12 (apk) | 2.21.6, 41.0.1-r3 |
| Medium | GHSA-mhm7-754m-9p8w | jackson-databind 2.21.3 (java-archive) | 2.21.5 |

<details><summary>Removed Critical/High (63 of 343 removed)</summary>

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Critical | CVE-2025-14813 (GHSA-574f-3g2m-x479) | bcprov-jdk18on 1.83 (java-archive) | 1.84 |
| Critical | CVE-2026-114406 | ca-certificates 2025.2.80_v9.0.305-91.el9 (rpm) | 2026.2.92_v9.0.319-90.3.el9_8 |
| High | CVE-2026-103111 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 10.40-7.el9_8 |
| High | CVE-2026-107364 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-112315 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-112316 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-112317 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-112318 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-112319 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-112320 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-112321 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-112322 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-112323 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-11822 | sqlite-libs 3.34.1-9.el9_7 (rpm) | 3.34.1-11.el9_8 |
| High | CVE-2026-11824 | sqlite-libs 3.34.1-9.el9_7 (rpm) | 3.34.1-11.el9_8 |
| High | CVE-2026-118380 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-119079 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-119373 | sqlite-libs 3.34.1-9.el9_7 (rpm) | - |
| High | CVE-2026-119374 | sqlite-libs 3.34.1-9.el9_7 (rpm) | - |
| High | CVE-2026-119379 | sqlite-libs 3.34.1-9.el9_7 (rpm) | - |
| High | CVE-2026-119586 | sqlite-libs 3.34.1-9.el9_7 (rpm) | - |
| High | CVE-2026-14456 | openssl-fips-provider 1:3.5.1-7.el9_7 (rpm)<br>openssl-libs 1:3.5.1-7.el9_7 (rpm) | 1:3.5.8-1.el9_8 |
| High | CVE-2026-22016 | openjdk 21.0.10 (binary) | 1.8.0_492, 11.0.31, 17.0.19, 21.0.11, 25.0.3, 26.0.1, 8.0.492 |
| High | CVE-2026-33845 | gnutls 3.8.3-10.el9_7 (rpm) | 3.8.10-4.el9_8 |
| High | CVE-2026-33846 | gnutls 3.8.3-10.el9_7 (rpm) | 3.8.10-4.el9_8 |
| High | CVE-2026-33870 (GHSA-pwqr-wmgm-9rr8) | netty-codec-http 4.1.130.Final (java-archive) | 4.1.132.Final |
| High | CVE-2026-33871 (GHSA-w9fj-cfpg-grvv) | netty-codec-http2 4.1.130.Final (java-archive) | 4.1.132.Final |
| High | CVE-2026-34282 | openjdk 21.0.10 (binary) | 1.8.0_492, 11.0.31, 17.0.19, 21.0.11, 25.0.3, 26.0.1, 8.0.492 |
| High | CVE-2026-3505 (GHSA-cj8j-37rh-8475) | bcpg-jdk18on 1.83 (java-archive) | 1.84 |
| High | CVE-2026-41254 | openjdk 21.0.10 (binary) | 1.8.0_502, 11.0.32, 17.0.20, 21.0.12, 25.0.4, 26.0.2, 8.0.502 |
| High | CVE-2026-42009 | gnutls 3.8.3-10.el9_7 (rpm) | 3.8.10-4.el9_8 |
| High | CVE-2026-42010 | gnutls 3.8.3-10.el9_7 (rpm) | 3.8.10-4.el9_8 |
| High | CVE-2026-42402 (GHSA-g36m-9g3m-2vmp) | neethi 3.2.1 (java-archive) | 3.2.2 |
| High | CVE-2026-42403 (GHSA-2hfh-9h53-qc24) | neethi 3.2.1 (java-archive) | 3.2.2 |
| High | CVE-2026-42579 (GHSA-cm33-6792-r9fm) | netty-codec-dns 4.1.128.Final (java-archive)<br>netty-codec-dns 4.1.130.Final (java-archive) | 4.1.133.Final |
| High | CVE-2026-42583 (GHSA-mj4r-2hfc-f8p6) | netty-codec 4.1.130.Final (java-archive) | 4.1.133.Final |
| High | CVE-2026-42584 (GHSA-57rv-r2g8-2cj3) | netty-codec-http 4.1.130.Final (java-archive) | 4.1.133.Final |
| High | CVE-2026-42587 (GHSA-f6hv-jmp6-3vwv) | netty-codec-http 4.1.130.Final (java-archive)<br>netty-codec-http2 4.1.130.Final (java-archive) | 4.1.133.Final |
| High | CVE-2026-45447 | openssl-fips-provider 1:3.5.1-7.el9_7 (rpm)<br>openssl-libs 1:3.5.1-7.el9_7 (rpm) | 1:3.5.5-4.el9_8 |
| High | CVE-2026-47063 | openjdk 21.0.10 (binary) | 1.8.0_502, 11.0.32, 17.0.20, 21.0.12, 25.0.4, 26.0.2, 8.0.502 |
| High | CVE-2026-4878 | libcap 2.48-10.el9 (rpm) | 2.48-10.el9_8.1 |
| High | CVE-2026-53613 | libblkid 2.37.4-21.el9_7 (rpm)<br>libmount 2.37.4-21.el9_7 (rpm)<br>libsmartcols 2.37.4-21.el9_7 (rpm)<br>libuuid 2.37.4-21.el9_7 (rpm) | 0:2.37.4-28.el9_9 |
| High | CVE-2026-53615 | libblkid 2.37.4-21.el9_7 (rpm)<br>libmount 2.37.4-21.el9_7 (rpm)<br>libsmartcols 2.37.4-21.el9_7 (rpm)<br>libuuid 2.37.4-21.el9_7 (rpm) | 0:2.37.4-28.el9_9.1 |
| High | CVE-2026-54369 | libacl 2.3.1-4.el9 (rpm) | 2.4.0-1.el9_8 |
| High | CVE-2026-5598 (GHSA-p93r-85wp-75v3) | bcprov-jdk18on 1.83 (java-archive) | 1.84 |
| High | CVE-2026-58016 | glib2 2.68.4-18.el9_7.1 (rpm) | 2.68.4-19.el9_8.2 |
| High | CVE-2026-63382 | libevent 2.1.12-8.el9_4 (rpm) | 2.1.13-1.el9_8 |
| High | CVE-2026-63383 | libevent 2.1.12-8.el9_4 (rpm) | 2.1.13-1.el9_8 |
| High | CVE-2026-63384 | libevent 2.1.12-8.el9_4 (rpm) | 2.1.13-1.el9_8 |
| High | CVE-2026-63385 | libevent 2.1.12-8.el9_4 (rpm) | 2.1.13-1.el9_8 |
| High | CVE-2026-63387 | libevent 2.1.12-8.el9_4 (rpm) | 2.1.13-1.el9_8 |
| High | CVE-2026-63388 | libevent 2.1.12-8.el9_4 (rpm) | 2.1.13-1.el9_8 |
| High | CVE-2026-71199 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-71200 | krb5-libs 1.21.1-8.el9_6 (rpm) | - |
| High | CVE-2026-74860 | libxml2 2.9.13-14.el9_7 (rpm) | 2.9.13-14.el9_8.5 |
| High | CVE-2026-8286 | curl-minimal 7.76.1-35.el9_7.3 (rpm)<br>libcurl-minimal 7.76.1-35.el9_7.3 (rpm) | 7.76.1-40.el9_8.5 |
| High | CVE-2026-8458 | curl-minimal 7.76.1-35.el9_7.3 (rpm)<br>libcurl-minimal 7.76.1-35.el9_7.3 (rpm) | 7.76.1-40.el9_8.7 |
| High | CVE-2026-84782 | openssl-fips-provider 1:3.5.1-7.el9_7 (rpm)<br>openssl-libs 1:3.5.1-7.el9_7 (rpm) | 1:3.5.8-2.el9_8 |
| High | CVE-2026-86140 | libxml2 2.9.13-14.el9_7 (rpm) | 2.9.13-14.el9_8.5 |
| High | CVE-2026-86145 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 10.40-7.el9_8 |
| High | CVE-2026-89161 | pcre2 10.40-6.el9 (rpm)<br>pcre2-syntax 10.40-6.el9 (rpm) | 10.40-7.el9_8 |
| High | CVE-2026-8927 | curl-minimal 7.76.1-35.el9_7.3 (rpm)<br>libcurl-minimal 7.76.1-35.el9_7.3 (rpm) | 7.76.1-40.el9_8.7 |
| High | CVE-2026-9547 | curl-minimal 7.76.1-35.el9_7.3 (rpm)<br>libcurl-minimal 7.76.1-35.el9_7.3 (rpm) | 7.76.1-40.el9_8.5 |

</details>

## ejbca-cert-manager-issuer

| Role | Image |
|---|---|
| Ours (local build) | `local/ejbca-cert-manager-issuer:2.2.2` (image ID `sha256:a14c22455a3c2e09fe321c4f8a89a5b5e434b5b11bbe7069f8276355d4d0251b`) |
| Chainguard base, builder | `cgr.dev/${CG_ORG}/go:1.27.3-dev@sha256:2bd68861c11e6e26e3b1ee3547432731708f3fff9c7c4aca1a11fec03539b12d` |
| Chainguard base, runtime | `cgr.dev/${CG_ORG}/static:latest@sha256:0872f256eebed4b70082cfe9e945e9dc07c733124007f4a43165725abd8c1462` |
| Upstream | `keyfactor/ejbca-cert-manager-issuer:2.2.2`<br>index `sha256:11e4056271ff1aaa1eb39da8df3ef388ea50513b7caa713aed0dfeb776da9ee0`, linux/arm64 manifest `sha256:94b8dccde909503a1e98b8be42bc59556d192d849d19659f20fadd0067f3791b` |

Reproduce these scans by hand:

```sh
grype docker:local/ejbca-cert-manager-issuer:2.2.2
grype --platform linux/arm64 registry:keyfactor/ejbca-cert-manager-issuer@sha256:11e4056271ff1aaa1eb39da8df3ef388ea50513b7caa713aed0dfeb776da9ee0
# the Chainguard base(s) on their own:
grype registry:cgr.dev/${CG_ORG}/go:1.27.3-dev@sha256:2bd68861c11e6e26e3b1ee3547432731708f3fff9c7c4aca1a11fec03539b12d
grype registry:cgr.dev/${CG_ORG}/static:latest@sha256:0872f256eebed4b70082cfe9e945e9dc07c733124007f4a43165725abd8c1462
```

| | Critical | High | Medium | Low | Negligible | Unknown | Total | Fix available |
|---|---|---|---|---|---|---|---|---|
| Ours | 1 | 7 | 2 | 0 | 0 | 1 | 11 | 11 |
| Upstream | 1 | 7 | 2 | 0 | 0 | 1 | 11 | 11 |

Unique vulnerabilities by severity (C/H/M/L): removed 0 / 0 / 0 / 0, shared 1 / 7 / 2 / 0, new 0 / 0 / 0 / 0.

### Shared (11)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Critical | CVE-2026-78663 (GO-2026-6612) | golang.org/x/net v0.54.0 (go-module) | 0.60.0 |
| High | CVE-2026-39821 (GO-2026-5026) | golang.org/x/net v0.54.0 (go-module) | 0.55.0 |
| High | CVE-2026-56852 (GO-2026-5970) | golang.org/x/text v0.37.0 (go-module) | 0.39.0 |
| High | CVE-2026-62290 (GHSA-8rvj-mm4h-c258) | github.com/cert-manager/cert-manager v1.18.2 (go-module) | 1.19.6 |
| High | CVE-2026-78659 (GO-2026-6603) | golang.org/x/net v0.54.0 (go-module) | 0.60.0 |
| High | CVE-2026-78660 (GO-2026-6610) | golang.org/x/net v0.54.0 (go-module) | 0.60.0 |
| High | CVE-2026-78669 (GO-2026-6611) | golang.org/x/net v0.54.0 (go-module) | 0.60.0 |
| High | CVE-2026-97032 (GO-2026-6617) | golang.org/x/net v0.54.0 (go-module) | 0.60.0 |
| Medium | CVE-2026-25518 (GHSA-gx3x-vq4p-mhhv) | github.com/cert-manager/cert-manager v1.18.2 (go-module) | 1.18.5 |
| Medium | CVE-2026-32952 (GHSA-pjcq-xvwq-hhpj) | github.com/Azure/go-ntlmssp v0.0.0-20221128193559-754e69321358 (go-module) | 0.1.1 |
| Unknown | CVE-2026-97054 (GO-2026-6859) | stdlib go1.27.3 (go-module) | 1.26.11, 1.27.4 |

## postgis-cloudnative-pg

| Role | Image |
|---|---|
| Ours (local build) | `local/postgis-cloudnative-pg:18.6-3.7.0` (image ID `sha256:906cb57cf000cde2618ab0de2b9a3528f5426eef20006d2c9bfee366e59f5be3`) |
| Chainguard base, builder | `cgr.dev/${CG_ORG}/postgres-cloudnative-pg:18.6-dev@sha256:5bb6acfb46befcd2b5269c8c71cb39f6ac3ac8717c86d7b37a4176365db4a7a4` |
| Chainguard base, runtime | `cgr.dev/${CG_ORG}/postgres-cloudnative-pg:18.6@sha256:3c939bbc796b919e14c243cd13c4f726929b131b4fb8ebdeeaedaa07b675d024` |
| Upstream | `ghcr.io/cloudnative-pg/postgis:18.6-3.7.0-system-trixie`<br>index `sha256:ef027e28d6bf8a77319e2df389f93ffc1af913d0271a28242b7c95694a8aeb45`, linux/arm64 manifest `sha256:0c7162e5bdf3d4d0ba69bdb36a30638852de227dbee6116d6a51b3e7c7382635` |

Reproduce these scans by hand:

```sh
grype docker:local/postgis-cloudnative-pg:18.6-3.7.0
grype --platform linux/arm64 registry:ghcr.io/cloudnative-pg/postgis@sha256:ef027e28d6bf8a77319e2df389f93ffc1af913d0271a28242b7c95694a8aeb45
# the Chainguard base(s) on their own:
grype registry:cgr.dev/${CG_ORG}/postgres-cloudnative-pg:18.6-dev@sha256:5bb6acfb46befcd2b5269c8c71cb39f6ac3ac8717c86d7b37a4176365db4a7a4
grype registry:cgr.dev/${CG_ORG}/postgres-cloudnative-pg:18.6@sha256:3c939bbc796b919e14c243cd13c4f726929b131b4fb8ebdeeaedaa07b675d024
```

| | Critical | High | Medium | Low | Negligible | Unknown | Total | Fix available |
|---|---|---|---|---|---|---|---|---|
| Ours | 0 | 8 | 2 | 1 | 0 | 10 | 21 | 18 |
| Upstream | 33 | 234 | 221 | 69 | 334 | 40 | 931 | 0 |

Unique vulnerabilities by severity (C/H/M/L): removed 16 / 90 / 79 / 28, shared 0 / 1 / 2 / 0, new 0 / 1 / 0 / 1.

### New in ours (6)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| High | CVE-2026-125350 | libxslt 1.1.45-r5 (apk) | 1.1.45-r6 |
| Low | CVE-2026-103995 | python-3.12 3.12.16_git20261030-r0 (apk) | - |
| Unknown | CVE-2026-125346 | libxslt 1.1.45-r5 (apk) | 1.1.45-r6 |
| Unknown | GHSA-7wc9-84fm-gg25 | libxslt 1.1.45-r5 (apk) | 1.1.45-r6 |
| Unknown | GHSA-8rvm-662m-jvqv | glibc-2.44 2.44-r15 (apk)<br>glibc-2.44-locale-en 2.44-r15 (apk)<br>glibc-2.44-locale-posix 2.44-r15 (apk)<br>ld-linux-2.44 2.44-r15 (apk)<br>libcrypt1-2.44 2.44-r15 (apk)<br>posix-libc-utils-2.44 2.44-r15 (apk)<br>posix-libc-utils-bin-2.44 2.44-r15 (apk) | 2.44-r16 |
| Unknown | GHSA-rm6p-3338-xx33 | libxslt 1.1.45-r5 (apk) | 1.1.45-r6 |

### Shared (3)

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| High | CVE-2026-84243 | glibc-2.44 2.44-r15 (apk)<br>glibc-2.44-locale-en 2.44-r15 (apk)<br>glibc-2.44-locale-posix 2.44-r15 (apk)<br>ld-linux-2.44 2.44-r15 (apk)<br>libcrypt1-2.44 2.44-r15 (apk)<br>posix-libc-utils-2.44 2.44-r15 (apk)<br>posix-libc-utils-bin-2.44 2.44-r15 (apk) | 2.44-r16 |
| Medium | CVE-2026-116566 | python-3.12 3.12.16_git20261030-r0 (apk) | - |
| Medium | CVE-2026-15534 | perl 5.44.0-r5 (apk) | - |

<details><summary>Removed Critical/High (106 of 396 removed)</summary>

| Severity | Vulnerability | Package(s) | Fixed in |
|---|---|---|---|
| Critical | CVE-2026-10536 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| Critical | CVE-2026-11856 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| Critical | CVE-2026-18924 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| Critical | CVE-2026-19445 | libpython3.13-minimal 3.13.5-2+deb13u5 (deb)<br>libpython3.13-stdlib 3.13.5-2+deb13u5 (deb)<br>python3.13 3.13.5-2+deb13u5 (deb)<br>python3.13-minimal 3.13.5-2+deb13u5 (deb) | - |
| Critical | CVE-2026-19931 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| Critical | CVE-2026-44172 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| Critical | CVE-2026-4738 | gdal-data 3.13.3+dfsg-2.pgdg13+1 (deb)<br>gdal-plugins 3.13.3+dfsg-2.pgdg13+1 (deb)<br>libgdal39 3.13.3+dfsg-2.pgdg13+1 (deb) | - |
| Critical | CVE-2026-49261 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| Critical | CVE-2026-52490 | libtiff6 4.7.0-3+deb13u3 (deb) | - |
| Critical | CVE-2026-6653 | libxml2 2.12.7+dfsg+really2.9.14-2.1+deb13u3 (deb) | - |
| Critical | CVE-2026-85746 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| Critical | CVE-2026-86414 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| Critical | CVE-2026-8926 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| Critical | CVE-2026-9079 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| Critical | CVE-2026-92262 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| Critical | CVE-2026-92388 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2025-14932 | libnetcdf22 1:4.9.3-1 (deb) | - |
| High | CVE-2025-14933 | libnetcdf22 1:4.9.3-1 (deb) | - |
| High | CVE-2025-14934 | libnetcdf22 1:4.9.3-1 (deb) | - |
| High | CVE-2025-14935 | libnetcdf22 1:4.9.3-1 (deb) | - |
| High | CVE-2025-14936 | libnetcdf22 1:4.9.3-1 (deb) | - |
| High | CVE-2025-69720 | libncursesw6 6.5+20250216-2 (deb)<br>libtinfo6 6.5+20250216-2 (deb)<br>ncurses-base 6.5+20250216-2 (deb)<br>ncurses-bin 6.5+20250216-2 (deb) | - |
| High | CVE-2026-102010 | gcc-14-base 14.2.0-19 (deb)<br>libgcc-s1 14.2.0-19 (deb)<br>libgfortran5 14.2.0-19 (deb)<br>libgomp1 14.2.0-19 (deb)<br>libstdc++6 14.2.0-19 (deb) | - |
| High | CVE-2026-102523 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| High | CVE-2026-103484 | postgresql-18-pgvector 0.8.7-1.pgdg13+1 (deb) | - |
| High | CVE-2026-107161 | libsasl2-2 2.1.28+dfsg1-9 (deb)<br>libsasl2-modules 2.1.28+dfsg1-9 (deb)<br>libsasl2-modules-db 2.1.28+dfsg1-9 (deb) | - |
| High | CVE-2026-107705 | libpoppler147 25.03.0-5+deb13u4 (deb) | - |
| High | CVE-2026-107778 | libgssapi-krb5-2 1.21.3-5+deb13u1 (deb)<br>libk5crypto3 1.21.3-5+deb13u1 (deb)<br>libkrb5-3 1.21.3-5+deb13u1 (deb)<br>libkrb5support0 1.21.3-5+deb13u1 (deb) | - |
| High | CVE-2026-107815 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| High | CVE-2026-107818 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| High | CVE-2026-107821 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| High | CVE-2026-107823 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| High | CVE-2026-107928 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-107929 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-112314 | libgssapi-krb5-2 1.21.3-5+deb13u1 (deb)<br>libk5crypto3 1.21.3-5+deb13u1 (deb)<br>libkrb5-3 1.21.3-5+deb13u1 (deb)<br>libkrb5support0 1.21.3-5+deb13u1 (deb) | - |
| High | CVE-2026-112320 | libgssapi-krb5-2 1.21.3-5+deb13u1 (deb)<br>libk5crypto3 1.21.3-5+deb13u1 (deb)<br>libkrb5-3 1.21.3-5+deb13u1 (deb)<br>libkrb5support0 1.21.3-5+deb13u1 (deb) | - |
| High | CVE-2026-112321 | libgssapi-krb5-2 1.21.3-5+deb13u1 (deb)<br>libk5crypto3 1.21.3-5+deb13u1 (deb)<br>libkrb5-3 1.21.3-5+deb13u1 (deb)<br>libkrb5support0 1.21.3-5+deb13u1 (deb) | - |
| High | CVE-2026-112322 | libgssapi-krb5-2 1.21.3-5+deb13u1 (deb)<br>libk5crypto3 1.21.3-5+deb13u1 (deb)<br>libkrb5-3 1.21.3-5+deb13u1 (deb)<br>libkrb5support0 1.21.3-5+deb13u1 (deb) | - |
| High | CVE-2026-112323 | libgssapi-krb5-2 1.21.3-5+deb13u1 (deb)<br>libk5crypto3 1.21.3-5+deb13u1 (deb)<br>libkrb5-3 1.21.3-5+deb13u1 (deb)<br>libkrb5support0 1.21.3-5+deb13u1 (deb) | - |
| High | CVE-2026-113351 | libexpat1 2.9.0-1~deb13u1 (deb) | - |
| High | CVE-2026-115504 | libcfitsio10t64 4.6.2-2 (deb) | - |
| High | CVE-2026-115506 | libexpat1 2.9.0-1~deb13u1 (deb) | - |
| High | CVE-2026-117610 | libexpat1 2.9.0-1~deb13u1 (deb) | - |
| High | CVE-2026-118370 | libexpat1 2.9.0-1~deb13u1 (deb) | - |
| High | CVE-2026-119079 | libgssapi-krb5-2 1.21.3-5+deb13u1 (deb)<br>libk5crypto3 1.21.3-5+deb13u1 (deb)<br>libkrb5-3 1.21.3-5+deb13u1 (deb)<br>libkrb5support0 1.21.3-5+deb13u1 (deb) | - |
| High | CVE-2026-119373 | libsqlite3-0 3.46.1-7+deb13u2 (deb) | - |
| High | CVE-2026-119374 | libsqlite3-0 3.46.1-7+deb13u2 (deb) | - |
| High | CVE-2026-119379 | libsqlite3-0 3.46.1-7+deb13u2 (deb) | - |
| High | CVE-2026-12064 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-13608 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-14164 | libarchive13t64 3.7.4-4+deb13u1 (deb) | - |
| High | CVE-2026-15308 | libpython3.13-minimal 3.13.5-2+deb13u5 (deb)<br>libpython3.13-stdlib 3.13.5-2+deb13u5 (deb)<br>python3.13 3.13.5-2+deb13u5 (deb)<br>python3.13-minimal 3.13.5-2+deb13u5 (deb) | - |
| High | CVE-2026-19499 | libc-bin 2.41-12+deb13u4 (deb)<br>libc-l10n 2.41-12+deb13u4 (deb)<br>libc6 2.41-12+deb13u4 (deb)<br>locales 2.41-12+deb13u4 (deb)<br>locales-all 2.41-12+deb13u4 (deb) | - |
| High | CVE-2026-19553 | libpython3.13-minimal 3.13.5-2+deb13u5 (deb)<br>libpython3.13-stdlib 3.13.5-2+deb13u5 (deb)<br>python3.13 3.13.5-2+deb13u5 (deb)<br>python3.13-minimal 3.13.5-2+deb13u5 (deb) | - |
| High | CVE-2026-24882 | dirmngr 2.4.7-21+deb13u1+b5 (deb)<br>gnupg 2.4.7-21+deb13u1 (deb)<br>gnupg-l10n 2.4.7-21+deb13u1 (deb)<br>gpg 2.4.7-21+deb13u1+b5 (deb)<br>gpg-agent 2.4.7-21+deb13u1+b5 (deb)<br>gpgconf 2.4.7-21+deb13u1+b5 (deb)<br>gpgsm 2.4.7-21+deb13u1+b5 (deb) | - |
| High | CVE-2026-3172 | postgresql-18-pgvector 0.8.7-1.pgdg13+1 (deb) | - |
| High | CVE-2026-44168 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| High | CVE-2026-44171 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| High | CVE-2026-48163 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| High | CVE-2026-48165 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| High | CVE-2026-49014 | gdal-data 3.13.3+dfsg-2.pgdg13+1 (deb)<br>gdal-plugins 3.13.3+dfsg-2.pgdg13+1 (deb)<br>libgdal39 3.13.3+dfsg-2.pgdg13+1 (deb) | - |
| High | CVE-2026-5435 | libc-bin 2.41-12+deb13u4 (deb)<br>libc-l10n 2.41-12+deb13u4 (deb)<br>libc6 2.41-12+deb13u4 (deb)<br>locales 2.41-12+deb13u4 (deb)<br>locales-all 2.41-12+deb13u4 (deb) | - |
| High | CVE-2026-54369 | libacl1 2.3.2-2+b1 (deb) | - |
| High | CVE-2026-54370 | libacl1 2.3.2-2+b1 (deb) | - |
| High | CVE-2026-7210 | libpython3.13-minimal 3.13.5-2+deb13u5 (deb)<br>libpython3.13-stdlib 3.13.5-2+deb13u5 (deb)<br>python3.13 3.13.5-2+deb13u5 (deb)<br>python3.13-minimal 3.13.5-2+deb13u5 (deb) | - |
| High | CVE-2026-73515 | postgresql-18-postgis-3 3.7.0+dfsg-1.pgdg13+1 (deb)<br>postgresql-18-postgis-3-scripts 3.7.0+dfsg-1.pgdg13+1 (deb) | - |
| High | CVE-2026-74860 | libxml2 2.12.7+dfsg+really2.9.14-2.1+deb13u3 (deb) | - |
| High | CVE-2026-76642 | bsdutils 1:2.41.5-0+deb13u1 (deb)<br>libblkid1 2.41.5-0+deb13u1 (deb)<br>liblastlog2-2 2.41.5-0+deb13u1 (deb)<br>libmount1 2.41.5-0+deb13u1 (deb)<br>libsmartcols1 2.41.5-0+deb13u1 (deb)<br>libuuid1 2.41.5-0+deb13u1 (deb)<br>login 1:4.16.0-2+really2.41.5-0+deb13u1 (deb)<br>mount 2.41.5-0+deb13u1 (deb)<br>util-linux 2.41.5-0+deb13u1 (deb) | - |
| High | CVE-2026-78408 | bsdutils 1:2.41.5-0+deb13u1 (deb)<br>libblkid1 2.41.5-0+deb13u1 (deb)<br>liblastlog2-2 2.41.5-0+deb13u1 (deb)<br>libmount1 2.41.5-0+deb13u1 (deb)<br>libsmartcols1 2.41.5-0+deb13u1 (deb)<br>libuuid1 2.41.5-0+deb13u1 (deb)<br>login 1:4.16.0-2+really2.41.5-0+deb13u1 (deb)<br>mount 2.41.5-0+deb13u1 (deb)<br>util-linux 2.41.5-0+deb13u1 (deb) | - |
| High | CVE-2026-78409 | bsdutils 1:2.41.5-0+deb13u1 (deb)<br>libblkid1 2.41.5-0+deb13u1 (deb)<br>liblastlog2-2 2.41.5-0+deb13u1 (deb)<br>libmount1 2.41.5-0+deb13u1 (deb)<br>libsmartcols1 2.41.5-0+deb13u1 (deb)<br>libuuid1 2.41.5-0+deb13u1 (deb)<br>login 1:4.16.0-2+really2.41.5-0+deb13u1 (deb)<br>mount 2.41.5-0+deb13u1 (deb)<br>util-linux 2.41.5-0+deb13u1 (deb) | - |
| High | CVE-2026-78410 | bsdutils 1:2.41.5-0+deb13u1 (deb)<br>libblkid1 2.41.5-0+deb13u1 (deb)<br>liblastlog2-2 2.41.5-0+deb13u1 (deb)<br>libmount1 2.41.5-0+deb13u1 (deb)<br>libsmartcols1 2.41.5-0+deb13u1 (deb)<br>libuuid1 2.41.5-0+deb13u1 (deb)<br>login 1:4.16.0-2+really2.41.5-0+deb13u1 (deb)<br>mount 2.41.5-0+deb13u1 (deb)<br>util-linux 2.41.5-0+deb13u1 (deb) | - |
| High | CVE-2026-80229 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-80230 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-80255 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-8086 | gdal-data 3.13.3+dfsg-2.pgdg13+1 (deb)<br>gdal-plugins 3.13.3+dfsg-2.pgdg13+1 (deb)<br>libgdal39 3.13.3+dfsg-2.pgdg13+1 (deb) | - |
| High | CVE-2026-8087 | gdal-data 3.13.3+dfsg-2.pgdg13+1 (deb)<br>gdal-plugins 3.13.3+dfsg-2.pgdg13+1 (deb)<br>libgdal39 3.13.3+dfsg-2.pgdg13+1 (deb) | - |
| High | CVE-2026-82049 | libpython3.13-minimal 3.13.5-2+deb13u5 (deb)<br>libpython3.13-stdlib 3.13.5-2+deb13u5 (deb)<br>python3.13 3.13.5-2+deb13u5 (deb)<br>python3.13-minimal 3.13.5-2+deb13u5 (deb) | - |
| High | CVE-2026-82209 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-82560 | libperl5.40 5.40.1-6+deb13u1 (deb)<br>perl 5.40.1-6+deb13u1 (deb)<br>perl-base 5.40.1-6+deb13u1 (deb)<br>perl-modules-5.40 5.40.1-6+deb13u1 (deb) | - |
| High | CVE-2026-86047 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |
| High | CVE-2026-86095 | libnetcdf22 1:4.9.3-1 (deb) | - |
| High | CVE-2026-86138 | libxml2 2.12.7+dfsg+really2.9.14-2.1+deb13u3 (deb) | - |
| High | CVE-2026-86139 | libxml2 2.12.7+dfsg+really2.9.14-2.1+deb13u3 (deb) | - |
| High | CVE-2026-86140 | libxml2 2.12.7+dfsg+really2.9.14-2.1+deb13u3 (deb) | - |
| High | CVE-2026-86142 | libxml2 2.12.7+dfsg+really2.9.14-2.1+deb13u3 (deb) | - |
| High | CVE-2026-86143 | libxml2 2.12.7+dfsg+really2.9.14-2.1+deb13u3 (deb) | - |
| High | CVE-2026-86144 | libxml2 2.12.7+dfsg+really2.9.14-2.1+deb13u3 (deb) | - |
| High | CVE-2026-86409 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-86410 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-87862 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-87863 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-87864 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-87865 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-88373 | libde265-0 1.0.15-1+deb13u2 (deb) | - |
| High | CVE-2026-8932 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-9080 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-92386 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-92387 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-92389 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-92390 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-92391 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-94266 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-9538 | libperl5.40 5.40.1-6+deb13u1 (deb)<br>perl 5.40.1-6+deb13u1 (deb)<br>perl-base 5.40.1-6+deb13u1 (deb)<br>perl-modules-5.40 5.40.1-6+deb13u1 (deb) | - |
| High | CVE-2026-9545 | libcurl3t64-gnutls 8.14.1-2+deb13u7 (deb)<br>libcurl4t64 8.14.1-2+deb13u7 (deb) | - |
| High | CVE-2026-95619 | gcc-14-base 14.2.0-19 (deb)<br>libgcc-s1 14.2.0-19 (deb)<br>libgfortran5 14.2.0-19 (deb)<br>libgomp1 14.2.0-19 (deb)<br>libstdc++6 14.2.0-19 (deb) | - |
| High | CVE-2026-97380 | libmariadb3 1:11.8.6-0+deb13u1 (deb)<br>mariadb-common 1:11.8.6-0+deb13u1 (deb) | - |

</details>

