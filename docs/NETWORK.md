# Building inside a corporate network

This guide covers builds where the internet is reachable only through an artifact repository (Artifactory, Nexus or similar). The examples use `repo.example.com` and `registry.example.com`; replace them with your own hosts.

Every fetch in this repo is pinned:
- base images by digest;
- source code by commit SHA;
- downloads by SHA-256, SHA-512 or GPG signature;
- Wolfi packages by exact version, in lock files.

A mirror therefore changes **where** the bytes come from, never **what** they are. If a mirror serves different bytes, the build fails.

## 1. What the build fetches

| Source | Public location | Used by | Setting |
|---|---|---|---|
| Chainguard base images | `cgr.dev/<org>/…` | all images | `CG_REGISTRY` |
| Wolfi packages (APK) | `apk.cgr.dev/<org>` | all builder stages, plus four runtimes | the base image's `/etc/apk/repositories` ([section 4](#4-wolfi-packages-apk)) |
| Go modules | `proxy.golang.org`, `sum.golang.org` | issuer, operator | `GOPROXY`, `GOSUMDB` |
| Maven jars | Maven Central | broker-kubernetes, ejbca-ce | `MAVEN_MIRROR` |
| GitHub release downloads | `github.com/…/releases` | broker-kubernetes; the postgis test | `GITHUB_MIRROR` |
| Apache Artemis release | `archive.apache.org`, `downloads.apache.org` | broker-kubernetes | `ARTEMIS_URL`, `ARTEMIS_KEYS_URL` |
| Upstream source (git) | `github.com` | all images | `*_REPO` in `versions.env` ([section 5](#5-git-sources)) |
| Tools container | `cgr.dev/chainguard/wolfi-base` plus Wolfi packages | the make targets | `TOOLS_BASE` |
| Signature checks | Sigstore (TUF, Rekor) | `make build` | [section 6](#6-signature-verification) |
| Vulnerability DB | `grype.anchore.io` | `make scan`, `make report` | `GRYPE_DB_UPDATE_URL` |
| Test-only | the `charts/cert-manager` chart on `cgr.dev`; upstream images on `quay.io`, `ghcr.io` and `docker.io` | `make test`, `make scan` | `CG_REGISTRY`; `versions.env` |

## 2. Repositories to create

The names are suggestions. Chainguard's pull-through guides cover the details: [containers](https://www.chainguard.dev/docs/chainguard/containers/registry/pull-through-guides/artifactory-containers-pull-through) and [packages](https://www.chainguard.dev/docs/chainguard/containers/registry/pull-through-guides/artifactory-packages-pull-through).

| Name | Type | Upstream URL | Credentials | Notes |
|---|---|---|---|---|
| `cgr` | Docker remote | `https://cgr.dev/` (no path) | Chainguard pull token (`chainctl auth pull-token`) | Artifactory: enable Token Authentication. This one remote also serves the cert-manager Helm chart (OCI) |
| `cg-apk` | Alpine/APK remote | `https://apk.cgr.dev/<org>` | Chainguard APK pull token | Artifactory: enable *Disable URL Normalization* |
| `go-remote` | Go remote | `https://proxy.golang.org` (or Chainguard Libraries for Go) | Libraries token, if used | |
| `maven-remote` | Maven remote | Maven Central (or Chainguard Libraries for Java) | Libraries token, if used | |
| `github-releases` | Generic remote | `https://github.com/` | none | Release downloads only |
| `apache-archive`, `apache-downloads` | Generic remote | `https://archive.apache.org/dist/`, `https://downloads.apache.org/` | none | Artemis zip, `.asc` and KEYS |
| `grype` (optional) | Generic remote | `https://grype.anchore.io/databases` | none | Only for `make scan` and `make report` |
| `quay`, `ghcr`, `dockerhub` (optional) | Docker remote | `https://quay.io`, `https://ghcr.io`, `https://registry-1.docker.io` | per your policy | Only for the upstream comparisons |

If a Chainguard Libraries remote shares a virtual repository with a public one, the public one can silently answer first. Keep them separate.

## 3. Configure

Put this in `config.mk`, using only the lines you need:

```make
CG_ORG        = <your-chainguard-org>
CG_REGISTRY   = registry.example.com/cgr
TOOLS_BASE    = registry.example.com/cgr/chainguard/wolfi-base:latest

GOPROXY       = https://repo.example.com/api/go/go-remote
GOSUMDB       = sum.golang.org
MAVEN_MIRROR  = https://repo.example.com/maven-remote
GITHUB_MIRROR = https://repo.example.com/github-releases
ARTEMIS_URL      = https://repo.example.com/apache-archive/artemis/artemis/2.57.0/apache-artemis-2.57.0-bin.zip
ARTEMIS_KEYS_URL = https://repo.example.com/apache-downloads/artemis/KEYS

# Mirror credentials, as a BuildKit secret (never a build arg):
EXTRA_BUILD_FLAGS = --secret id=netrc,src=$(HOME)/.netrc
GRYPE_DB_UPDATE_URL = https://repo.example.com/grype/databases
```

Then:

```sh
docker login registry.example.com
make pin                      # pins digests for your org, resolved through the mirror
make build IMAGE=ejbca-cert-manager-issuer
make build                    # then all of them
```

Notes:
- **Digests** depend on your Chainguard org, not on the mirror. A pull-through remote serves identical manifests, so `make pin` gives the same result through the mirror as directly.
- **Remote "Project ID".** If your remote maps the org into the path itself (Artifactory's Project ID), set `CG_REGISTRY = registry.example.com` and `CG_ORG = <remote-name>`. Then also set `IMAGE_SYNCER` and `CUSTOM_IMAGE_BUILDER` ([section 6](#6-signature-verification)), because the org name no longer matches your Chainguard org.
- **`GOSUMDB = off`** is acceptable only if `sum.golang.org` can't be reached: `go mod verify` still checks every module against upstream's `go.sum`. Prefer proxying `sum.golang.org`.

Bring images up in this order. Each step adds one new kind of source, so failures are easy to place.

| Order | Image | New source |
|---|---|---|
| 1 | `ejbca-cert-manager-issuer` | bases, git, Go modules |
| 2 | `activemq-artemis-operator` | none new: same sources as 1 |
| 3 | `postgis-cloudnative-pg` | Wolfi packages into the runtime image |
| 4 | `activemq-artemis-broker-kubernetes` | Maven jars, GitHub releases, Apache release |
| 5 | `activemq-artemis-broker-init` | builds on image 4 |
| 6 | `ejbca-ce` | Maven JDBC drivers, a large APK lock |

## 4. Wolfi packages (APK)

The Dockerfiles use whatever `/etc/apk/repositories` the base image ships. The simplest setup is at the Chainguard org level: have the org's base images point APK at your `cg-apk` remote. Then no change is needed here.

Without that, each `apk add` step has to rewrite the repositories file from a BuildKit secret, within the same `RUN`:

```dockerfile
RUN --mount=type=secret,id=apk_auth \
    cp /etc/apk/repositories /tmp/repos.orig && \
    echo "https://$(cat /run/secrets/apk_auth)@repo.example.com/cg-apk/" > /etc/apk/repositories && \
    apk add --no-cache <packages> && \
    mv /tmp/repos.orig /etc/apk/repositories
```

Pass the secret with `EXTRA_BUILD_FLAGS = --secret id=apk_auth,env=APK_AUTH`. The lock files pin exact package versions, and the signing keys come from the base image, so a mirror can't substitute packages.

## 5. Git sources

Each `images/<name>/versions.env` lists its git repositories as `UPSTREAM_REPO` and other `*_REPO` keys, and pins each one by commit SHA. If `github.com` is blocked, mirror those repositories on your git server (GitLab, Bitbucket, Gitea …) and change the `*_REPO` lines to your mirror's URLs. The commit SHAs stay the same, and the build fails if the mirror's commit differs.

The image's `org.opencontainers.image.source` label records whichever URL you use, and the tests compare the label against the same file.

## 6. Signature verification

`make build` first verifies each base image with `cosign`, against your org's Chainguard signing identities.

- **Identities.** By default they're looked up with `chainctl`. For CI, look them up once (`chainctl iam account-associations describe <org> -o json`) and set `IMAGE_SYNCER` and `CUSTOM_IMAGE_BUILDER` in `config.mk`.
- **Signatures** are read from `CG_REGISTRY`, so your registry remote must proxy the `.sig` and attestation artifacts too. Sigstore (TUF root and Rekor) must be reachable; if it isn't, follow [Chainguard's air-gapped guide](https://www.chainguard.dev/docs/open-source/sigstore/cosign/verifying-in-air-gapped-environments).
- **Mirror credentials in the tools container.** `cosign` runs in the tools container, which receives only a short-lived `cgr.dev` token from `chainctl`. It has no credentials for your mirror. With a mirror, run `verify-bases` and `test` with your own host tools: `TOOLS_LOCAL=1 make build` (this needs `cosign`, `jq`, `helm` and `kubectl` on the host). Everything else works through the mirror as is.

## 7. TLS inspection and proxies

- **Corporate CA.** BuildKit's `docker-container` builder doesn't use the host's trust store. Create the builder with a config that trusts your CA, before the first `make build`:

  ```toml
  # buildkitd.toml
  [registry."registry.example.com"]
    ca = ["/etc/ssl/certs/corp-root-ca.pem"]
  ```

  ```sh
  docker buildx create --name rebuild-builder --driver docker-container --config buildkitd.toml
  ```

  The `git`, `curl` and `go` steps inside the builds need the CA too. The easiest way is to have your Chainguard org's base images include it.
- **HTTP proxy.** Pass it with `EXTRA_BUILD_FLAGS = --build-arg HTTPS_PROXY=… --build-arg NO_PROXY=…`. BuildKit predefines these build args and doesn't record them in the image.

## 8. CI outline

1. **Set up:** create the builder (with your CA, if you need one) and `docker login` to your registry. Expose mirror credentials only as `--secret`.
2. **Gate:** `make check-pins verify-bases`.
3. **Build:** `make build`, or `make multiarch` for releases. Keep `dist/*.oci.tar` as the artifact.
4. **Test:** create a kind cluster, then `make test KUBE_CONTEXT=kind-<name>`; the tests load the images into kind themselves.
5. **Scan:** `make scan`, and fail on new Critical findings, per your policy.
6. **Reproducibility:** run `make repro` nightly. A mismatch means an input changed, usually a package lock that needs refreshing.
7. **Publish:** push the OCI archive to your registry, then sign and attest it with your own key (`cosign sign`, `cosign attest --type spdxjson`).

See [REFERENCE.md](REFERENCE.md#troubleshooting) for troubleshooting.
