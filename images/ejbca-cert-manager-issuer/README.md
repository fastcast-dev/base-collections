# ejbca-cert-manager-issuer

Keyfactor's [EJBCA external issuer for cert-manager](https://github.com/Keyfactor/ejbca-cert-manager-issuer), rebuilt from source on Chainguard bases. A drop-in replacement for `keyfactor/ejbca-cert-manager-issuer`.

| | |
|---|---|
| Upstream | `Keyfactor/ejbca-cert-manager-issuer` tag `2.2.2`, commit `063003ff828a9a8f4855901c2fbab4115e7e51d8` |
| Licence | Apache-2.0 |
| Builder | `cgr.dev/${CG_ORG}/go:1.27.3-dev` |
| Runtime | `cgr.dev/${CG_ORG}/static` (no shell, no package manager) |
| User | `65532:65532` (same as upstream) |
| Entrypoint | `["/manager"]` (same as upstream) |
| Ports | 8080 metrics, 8081 `/healthz` and `/readyz` (same as upstream) |
| Platforms | linux/amd64, linux/arm64 |

All pins (source commit, base digests, chart versions) are in [`versions.env`](versions.env).

## Build and test

```sh
make build IMAGE=ejbca-cert-manager-issuer CG_ORG=<org>   # verifies base signatures first
make test  IMAGE=ejbca-cert-manager-issuer CG_ORG=<org>   # image checks, then OrbStack cluster test
make scan  IMAGE=ejbca-cert-manager-issuer                # grype counts, ours vs upstream
```

`test.sh` installs the Chainguard cert-manager chart and the **upstream** issuer chart from the same commit, changing only `image.repository`, `image.tag` and `image.pullPolicy`. It then checks the CRDs, health endpoints and an Issuer reconcile. It always uses the `orbstack` kube context. Set `KEEP=1` to leave the install in place, or `SKIP_CLUSTER=1` to run only the image checks.

## Using it with the upstream chart

```sh
helm upgrade --install ejbca-issuer deploy/charts/ejbca-cert-manager-issuer \
  --set image.repository=<your-registry>/ejbca-cert-manager-issuer \
  --set image.tag=2.2.2
```

Always set `image.tag`. The chart defaults it to `.Chart.Version`, which is `0.1.0` in the source tree; upstream's release workflow rewrites it.

## Deviations from upstream

| Area | Upstream | Here | Why |
|---|---|---|---|
| Builder | `golang:1.26` | Chainguard `go:1.27.3-dev` | Chainguard base, latest Go. `go.mod` needs >= 1.26.2. |
| Runtime | `gcr.io/distroless/static:nonroot` | Chainguard `static` | Same contract: UID 65532, no shell. |
| Build target | `go build cmd/main.go` | `go build ./cmd` (same single file) | Embeds the module path and `vcs.revision` in the build info; upstream's binary reports `command-line-arguments` and no revision. |
| Linker flags | none | `-trimpath -ldflags "-s -w -buildid="` | Reproducible output, and a 47.7 MB binary instead of 69.1 MB. Stack traces still carry function names. |
| Platforms | amd64, arm64, ppc64le, s390x | amd64, arm64 | Chainguard bases ship amd64 and arm64 only. |
| Labels | includes `created` | adds `base.name`, `base.digest`; no `created` | A timestamp would break reproducibility. |

Runtime behaviour, flags, ports, paths and RBAC needs are unchanged.

## Notes

- **CVEs come from upstream's `go.mod`.** x/net v0.54.0, x/text v0.37.0, cert-manager v1.18.2 and go-ntlmssp produce the same findings in this image and upstream's. govulncheck reports 9 of them as reachable. Bumping those modules builds and passes upstream's unit tests with 0 govulncheck findings. The bump isn't applied, to stay faithful to upstream; see `docs/SUMMARY.md`.
- **Go modules are fetched from `proxy.golang.org`** and verified against `go.sum` and `sum.golang.org`. Chainguard Libraries for Go can replace the public proxy once the org is entitled and the GOPROXY setup in the Chainguard docs has been followed.
- **Base digests are per org.** Run `make pin CG_ORG=<org>` after changing `CG_ORG`.
- **No FIPS variant.** Not built; Chainguard's FIPS builders (`go-fips`, FIPS JDK/JRE) are the starting point if one is needed.
