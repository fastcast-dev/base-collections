# activemq-artemis-operator

The [ArkMQ broker operator](https://github.com/arkmq-org/arkmq-org-broker-operator) (formerly `artemiscloud/activemq-artemis-operator`), rebuilt from source on Chainguard bases. A drop-in replacement for `quay.io/arkmq-org/activemq-artemis-operator`.

| | |
|---|---|
| Upstream | `arkmq-org/arkmq-org-broker-operator` tag `v2.2.2` (annotated), commit `c88f6db72919640fc967345e4eedf78dba761cda` |
| Licence | Apache-2.0 |
| Builder | `cgr.dev/${CG_ORG}/go:1.27.3-dev`, CGO on |
| Runtime | `cgr.dev/${CG_ORG}/glibc-dynamic` (no shell, no package manager) |
| User | `65532:65532` |
| Entrypoint | `["/home/activemq-artemis-operator/bin/entrypoint"]` |
| Ports | 8383 metrics, 8081 `/healthz` and `/readyz` (same as upstream) |
| Platforms | linux/amd64, linux/arm64 |

All pins are in [`versions.env`](versions.env).

## Build and test

```sh
make build IMAGE=activemq-artemis-operator CG_ORG=<org>
make test  IMAGE=activemq-artemis-operator CG_ORG=<org>
make scan  IMAGE=activemq-artemis-operator
```

`test.sh` installs the **upstream** chart from the same commit (`helm-charts/arkmq-org-broker-operator`), overriding only the image. It then checks the CRDs and health endpoints, and deploys an `ActiveMQArtemis` CR until it is `Deployed` and `Ready` and the broker logs AMQ221007.

- **Broker images:** upstream's 2.57.0 images (pinned in `versions.env`) by default. Set `BROKER_IMAGE` and `INIT_IMAGE` to test other broker images, e.g. ours.
- **Context and lock:** it always uses the `orbstack` context and takes a `mkdir` lock at `$LOCK_DIR/artemis` (default `${TMPDIR:-/tmp}/image-rebuild-locks`).
- **Options:** `KEEP=1` leaves the install in place; `SKIP_CLUSTER=1` runs only the image checks.

## Deviations from upstream

| Area | Upstream | Here | Why |
|---|---|---|---|
| Builder | `ubi9/go-toolset:1.25.9` | Chainguard `go:1.27.3-dev` | Chainguard base, latest Go |
| Runtime | `ubi9-minimal` plus `microdnf update` | Chainguard `glibc-dynamic` | Minimal glibc runtime. The binary links only `libc.so.6`, so no OpenSSL is added: upstream's OpenSSL link only matters with Red Hat's FIPS toolchain patch, and FIPS isn't needed here. |
| `bin/entrypoint` | `/bin/sh` script: `exec ${OPERATOR} $@` | symlink to the operator binary | Same behaviour, no shell. The script's `/etc/passwd` append can't run under the chart's `readOnlyRootFilesystem`. The chart's hard-coded `command:` path still works. |
| `ENTRYPOINT` | `["${USER_HOME}/bin/entrypoint"]` | literal path | Upstream's is broken: exec form doesn't expand variables, so a plain `docker run` fails. Upstream's manifests mask it with `command:`. |
| User | `1000` | `65532` (`USER_UID` updated to match) | Chainguard non-root default. The chart only requires `runAsNonRoot`, and every file is root-owned and read-only. |
| `BuildTimestamp` | `date` at build time | from `SOURCE_DATE_EPOCH` (the commit time) | Reproducible builds |
| Build target | `main.go` | `.` (the same single file) | Embeds `vcs.revision` in the build info |
| Linker flags | `-X …BuildTimestamp` | plus `-trimpath -s -w -buildid=` | Reproducible, smaller |

The env vars (`BROKER_NAME`, `USER_NAME`, `USER_HOME`, `OPERATOR`), paths, flags and ports are unchanged.

## Notes

- **The CVEs come from upstream's `go.mod` and the base.** Nine are in x/net v0.48.0 and x/text v0.33.0, and govulncheck reports 8 of those as reachable. One High (CVE-2026-84243) is in glibc 2.44-r15, which has no fix yet. Patching the Go dependencies is an open decision, as for the other Go images.
- **Base digests are per org.** Run `make pin CG_ORG=<org>` after changing `CG_ORG`.
