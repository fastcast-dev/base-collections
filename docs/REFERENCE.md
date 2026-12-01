# Reference

This page is detail you only need when something needs changing or goes wrong. Start with the [README](../README.md).

## All settings

Set them in `config.mk` or on the command line, which takes precedence. [`config.example.mk`](../config.example.mk) shows examples.

| Setting | Default | Purpose |
|---|---|---|
| `IMAGE` | all images | Which `images/<name>` a target acts on |
| `CG_ORG` | *(required)* | Chainguard org. Base digests depend on it, so run `make pin` after changing it |
| `CG_REGISTRY` | `cgr.dev` | Registry (host and path) serving the Chainguard bases, e.g. a pull-through remote |
| `GOPROXY`, `GOSUMDB` | Go defaults | Go module proxy and checksum DB (issuer and operator builders) |
| `MAVEN_MIRROR` | Maven Central | Replaces the Maven Central prefix for downloaded jars |
| `GITHUB_MIRROR` | `https://github.com` | Replaces the GitHub prefix for release downloads (broker jars, CNPG manifest in the postgis test) |
| `EXTRA_BUILD_FLAGS` | empty | Extra `docker buildx build` flags, e.g. `--secret id=netrc,src=$(HOME)/.netrc` for mirror credentials |
| `IMAGE_SYNCER`, `CUSTOM_IMAGE_BUILDER` | looked up with `chainctl` | Your org's signing identities (UIDPs) for `verify-bases`. Set them in CI to skip the lookup |
| `ARCH` | Docker's architecture | Platform for `build`, `scan` and `repro` |
| `PLATFORMS` | `linux/amd64,linux/arm64` | Platforms for `make multiarch` |
| `BUILDER` | `rebuild-builder` | buildx builder name (created with the `docker-container` driver if missing) |
| `TOOLS_LOCAL` | `0` | `1` uses host tools instead of the tools container |
| `TOOLS_BASE` | `cgr.dev/chainguard/wolfi-base@sha256:…` | Base of the tools container |
| `GRYPE_DB_UPDATE_URL` | grype's default | Vulnerability DB mirror |
| *any `versions.env` key* | from the file | Overrides that value for the build, e.g. `ARTEMIS_URL` |

### Test settings

| Setting | Default | Purpose |
|---|---|---|
| `KUBE_CONTEXT` | `orbstack` | Cluster for the tests; never the current context. Contexts containing `prod` are refused. On `kind-<name>`, the local images are loaded into kind automatically |
| `SKIP_CLUSTER` | `0` | `1` runs only the image checks |
| `KEEP` | `0` | `1` leaves the test resources installed in the cluster |
| `LOCK_DIR` | `dist/tmp/image-rebuild-locks` | Locks for cluster-wide installs (cert-manager, CNPG, Artemis CRDs), so parallel runs don't collide |
| `BROKER_IMAGE`, `INIT_IMAGE` | upstream images | Operator test: use our broker and init images instead |
| `TEST_NAMESPACE` | per image | Namespace for the operator and postgis tests |
| `PG_TEST_IMAGE` | our PostGIS if built, else `POSTGRES_TEST_IMAGE` | ejbca-ce: PostgreSQL for the database test |
| `SKIP_PARITY` | `0` | broker-kubernetes: `1` skips the file-by-file comparison with upstream (about 1 GB of exports) |
| `COMPARE_UPSTREAM` | `1` | broker-init: `0` skips the byte-for-byte yacfg comparison with upstream |

## versions.env keys

Each image's versions, pins and checksums live in `images/<name>/versions.env`. Every key is passed to the build as a build arg.

| Key | Purpose |
|---|---|
| `UPSTREAM_REPO`, `UPSTREAM_COMMIT`, `UPSTREAM_VERSION`, `UPSTREAM_LICENSE` | Source, fetched by commit SHA. The version becomes the image tag and the OCI labels |
| `UPSTREAM_TAG` | The git tag for `UPSTREAM_VERSION`, e.g. `r${UPSTREAM_VERSION}`. `make bump` and `make check-versions` use it |
| `# renovate:` comments | Tell Renovate which upstream to watch for the line below ([README](../README.md#automated-update-prs-renovate)) |
| `UPSTREAM_IMAGE` | The upstream image this one replaces (`make scan`, `make report`) |
| `SOURCE_DATE_EPOCH` | Upstream commit time. Every timestamp in the image is set to it |
| `BASE_BUILDER`, `BASE_RUNTIME` | `<image>:<tag>@sha256:<digest>`. Must match the Dockerfile `FROM` lines (`make check-pins`); `make pin` updates both |
| `*_REPO`, `*_COMMIT` | Extra source repos (`BROKER_IMAGE_REPO`, `CCT_MODULE_REPO`, `YACFG_REPO`, `ISSUER_REPO`) |
| `*_URL`, `*_SHA256`, `*_SHA512` | Downloads and their checksums |
| `APK_LOCK`, `*_PKG`, `packages.lock` | Exact Wolfi package pins |
| `BROKER_DIGEST_<arch>` | broker-init only, optional: require one exact broker build |
| `CERT_MANAGER_CHART`, `TEST_*` | Test-only dependencies |

To move to a newer upstream release: change `UPSTREAM_VERSION`, run `make bump IMAGE=<name>` (commit, `SOURCE_DATE_EPOCH`, upstream image tag), update any checksums, then run `make build test IMAGE=<name>`. To move to newer bases, run `make pin`, or change a `BASE_*` tag first and then run it.

## How the tools container works

`scripts/tools.sh <command>` runs a command in the image built from `tools/Dockerfile`. The image is built on first use and rebuilt only when `tools/` changes.

- **Mounts.** The repo is mounted at its own path, with `TMPDIR=dist/tmp`, and so is the Docker socket. That way the tests can `docker run -v` their temp directories.
- **Caches.** The grype DB and Sigstore root live in `.tools-cache/`.
- **`--auth`:** the host runs `chainctl auth token --audience cgr.dev` and pipes the token in on stdin. The container writes it to a tmpfs Docker config, so it never lands on disk, in an env var or in a build arg.
- **`--kube`:** passes a kubeconfig holding only `KUBE_CONTEXT`. The context is looked up in `$KUBECONFIG`, `~/.kube/config` and `~/.orbstack/k8s/config.yml`. The kubeconfig is written to `dist/tmp` with mode 600 and deleted afterwards.
- **`--host-net`:** used by the tests, which reach published ports and port-forwards on `localhost`.

`make tools-shell` opens a shell with the same setup.

## Conventions

- Every base is `${CG_REGISTRY}/${CG_ORG}/<image>@sha256:…`, with the tag in a comment above it.
- Base signatures are checked against the org's Chainguard signing identities (issuer `https://issuer.enforce.dev`).
- Source is fetched by commit SHA, and the build fails if `HEAD` doesn't match. Every download is checksum-verified.
- Builds are reproducible (`make repro`).
- Runtime images run as non-root, with exec-form entrypoints and OCI labels. Where an image keeps a shell, its README says why.
- Credentials never go in build args or files. Use `docker login`, `chainctl auth configure-docker` or BuildKit `--secret`.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `CG_ORG is not set` | No `config.mk` | `cp config.example.mk config.mk` and set `CG_ORG` |
| `401 Unauthorized` pulling a base | Docker isn't logged in to the registry | `chainctl auth login && chainctl auth configure-docker`, or `docker login <mirror>` |
| `tools: no cgr.dev token on stdin` | `chainctl` has no session | `chainctl auth login` |
| `verify-bases.sh: could not resolve signing identities` | No `chainctl` session, or the org name is a mirror path | `chainctl auth login`, or set `IMAGE_SYNCER` / `CUSTOM_IMAGE_BUILDER` |
| `cosign verify` fails behind a mirror | The tools container has no mirror credentials, or the remote doesn't proxy signatures | `TOOLS_LOCAL=1` ([NETWORK.md, section 6](NETWORK.md#6-signature-verification)); check the remote's include patterns |
| `manifest unknown` through a mirror | The remote URL has a path (`https://cgr.dev/<org>`) | The remote URL must be exactly `https://cgr.dev/` |
| `UNTRUSTED signature` or a bad index from `apk` | URL normalisation is on in the APK remote | Enable *Disable URL Normalization*; keep the base's `/etc/apk/keys` |
| `apk`: package version not found | A lock file pins a version that has been withdrawn | Refresh the lock (see the image README), rebuild and retest |
| `checksum mismatch` (Go, jar or download) | The mirror served different bytes, or an HTML error page | Investigate before going further. Never bypass a checksum |
| `x509: certificate signed by unknown authority` | The BuildKit builder or a builder stage lacks your CA | [NETWORK.md, section 7](NETWORK.md#7-tls-inspection-and-proxies) |
| `run make build IMAGE=activemq-artemis-broker-kubernetes first` | broker-init builds on the broker image | Build the broker first; `make build` with no `IMAGE` does it in order |
| `tools.sh: kube context '…' not found` | No such cluster context | Enable OrbStack Kubernetes, or set `KUBE_CONTEXT` |
| Tests can't reach `localhost:<port>` | Host networking is off (Docker Desktop) | Enable it in Docker Desktop settings, or run with `TOOLS_LOCAL=1` |
| Test pods stuck in `ErrImageNeverPull` | The image isn't in the cluster | Use a `kind-<name>` context so the test loads it, or `kind load docker-image local/<name>:<version>` |
| `make repro` mismatch | An input changed, such as a package outside a lock | Compare the `syft` package lists of the two builds, and add the changed package to the lock |
