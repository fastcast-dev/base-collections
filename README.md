# Open-source images rebuilt on Chainguard bases

This repo builds six open-source images from upstream source, on Chainguard base images. Each one replaces its upstream image in the existing Helm charts and operators; only the image reference changes.

| Image | Version | Replaces |
|---|---|---|
| `ejbca-cert-manager-issuer` | 2.2.2 | `keyfactor/ejbca-cert-manager-issuer` |
| `activemq-artemis-operator` | 2.2.2 | `quay.io/arkmq-org/activemq-artemis-operator` |
| `postgis-cloudnative-pg` | 18.6-3.7.0 | `ghcr.io/cloudnative-pg/postgis` |
| `activemq-artemis-broker-kubernetes` | 3.0.7 | `quay.io/arkmq-org/arkmq-org-broker-kubernetes` |
| `activemq-artemis-broker-init` | 3.0.7 | `quay.io/arkmq-org/arkmq-org-broker-init` |
| `ejbca-ce` | 9.6.3 | `keyfactor/ejbca-ce` |

## What you need

- **Docker** with buildx (Docker Desktop, OrbStack or Docker Engine).
- **chainctl**, logged in: `chainctl auth login`, then `chainctl auth configure-docker`.
- **A Chainguard organization** with these base images: `go`, `static`, `glibc-dynamic`, `chainguard-base`, `python`, `jdk`, `postgres-cloudnative-pg`. The tests also use `postgres`, the cert-manager images and the `charts/cert-manager` chart.
- **For cluster tests only:** a local Kubernetes cluster, either OrbStack (the default) or kind.

You don't need anything else on the host. All other tools run in a container that the Makefile builds on first use.

## Quick start

```sh
cp config.example.mk config.mk     # then set CG_ORG = <your-chainguard-org>
make pin                           # once per org: pin the base image digests for your org
make build                         # build all six images
make test SKIP_CLUSTER=1           # image checks; plain `make test` adds the cluster tests
```

Each build produces:
- `local/<image>:<version>` in your local Docker;
- `dist/<image>.oci.tar`: an OCI archive with SBOM and SLSA provenance attestations.

Nothing is pushed anywhere (see [Publishing](#publishing)).

## Make commands

Run `make help` for this list. With no `IMAGE`, a target runs for every image, in build order. Add `IMAGE=<name>` to run it for one image.

| Command | What it does |
|---|---|
| `make pin` | Looks up the current base image digests for your org and writes them into `versions.env` and the `Dockerfile`. Run it once per org, and again whenever you want newer bases |
| `make bump` | After you change `UPSTREAM_VERSION`: sets `UPSTREAM_COMMIT`, `SOURCE_DATE_EPOCH` and the `UPSTREAM_IMAGE` tag to match the new release ([Updating versions](#updating-versions)) |
| `make check-versions` | Fails if `UPSTREAM_COMMIT` isn't the commit of the `UPSTREAM_VERSION` tag. CI runs it |
| `make build` | Verifies the base image signatures, then builds the image, loads it into Docker and writes `dist/<image>.oci.tar` |
| `make test` | Image checks, then a functional test on Kubernetes. `SKIP_CLUSTER=1` runs the image checks only |
| `make scan` | Vulnerability counts and image sizes, ours vs upstream |
| `make sbom` | SPDX SBOM into `dist/<image>.spdx.json` |
| `make all` | `build`, `sbom`, `scan`, `test` |
| `make multiarch` | `linux/amd64` and `linux/arm64` OCI archive into `dist/` |
| `make repro` | Rebuilds from scratch and checks the digest is identical |
| `make report` | Scans every image and its upstream, writes `docs/VULN-COMPARISON.md` |
| `make clean` | Removes `dist/` |

Examples: `make build IMAGE=ejbca-ce`, or `make all IMAGE=postgis-cloudnative-pg`.

## Configuration

Settings live in `config.mk`, copied from [`config.example.mk`](config.example.mk), which documents every option. Any setting can also go on the command line (`make build CG_ORG=…`), where it takes precedence.

| Setting | Default | When to set it |
|---|---|---|
| `CG_ORG` | none (required) | Always: your Chainguard org name |
| `CG_REGISTRY` | `cgr.dev` | When you pull Chainguard images through your own registry |
| `GOPROXY`, `MAVEN_MIRROR`, `GITHUB_MIRROR`, `ARTEMIS_URL` | public sources | When builds must download through internal mirrors |
| `EXTRA_BUILD_FLAGS` | empty | To give the build mirror credentials, e.g. `--secret id=netrc,src=$(HOME)/.netrc` |
| `KUBE_CONTEXT` | `orbstack` | When you test on another cluster, e.g. `kind-<name>` |

## Building inside a corporate network

By default the build fetches from `cgr.dev`, `apk.cgr.dev`, `github.com`, the Go module proxy, Maven Central and `archive.apache.org`. Every fetch is pinned by digest, commit SHA or checksum. A mirror therefore only changes where the bytes come from, never what they are, and the build fails if the bytes differ.

To build behind a mirror such as Artifactory or Nexus:
1. create a remote (proxy) repository for each source;
2. set the matching options in `config.mk`;
3. run `make pin`.

The step-by-step guide is [docs/NETWORK.md](docs/NETWORK.md). It lists the repositories to create, the settings for each, and a CI outline.

## Publishing

The repo never pushes images. To push one with Docker (tag it, then push):

```sh
docker tag local/ejbca-ce:9.6.3 registry.example.com/images/ejbca-ce:9.6.3
docker push registry.example.com/images/ejbca-ce:9.6.3
```

`dist/<image>.oci.tar` holds the same image together with its SBOM and provenance. Push that archive instead, using a tool such as `skopeo copy oci-archive:…`, if you want the attestations in your registry.

## Updating versions

Every version, pin and checksum for an image is in one file, `images/<name>/versions.env`. The Dockerfiles have no version strings of their own, except the base image digests, which `make pin` keeps in step with `versions.env`.

| What | Where | How to update |
|---|---|---|
| The app (upstream release) | `UPSTREAM_VERSION` | Change it (or merge the Renovate PR), then `make bump IMAGE=<name>` |
| Base images | `BASE_BUILDER`, `BASE_RUNTIME` and the Dockerfile `FROM` lines | `make pin` for new digests of the same tags. For a new tag (e.g. `go:1.28-dev`), edit the tag in `versions.env` first |
| Downloads | `*_VERSION`, `*_URL` with `*_SHA256` / `*_SHA512` | Change the version and the checksum together. A stale checksum fails the build |
| Other source repos | `*_REPO`, `*_COMMIT` | Use the commit the new upstream release pins |
| Wolfi packages | `*_PKG`, `APK_LOCK`, `packages.lock` | See below |

To move an image to a new upstream release:

```sh
# 1. edit UPSTREAM_VERSION in images/<name>/versions.env
make bump IMAGE=<name>              # 2. commit SHA, timestamp and upstream image tag
grep -rn '<old-version>' images/    # 3. anything else still on the old version
make build test IMAGE=<name>        # 4. a stale checksum or lock fails here
```

Image-specific extras:
- **The two Artemis broker images** move together. Also take `ARTEMIS_*`, `BROKER_IMAGE_COMMIT`, `CCT_MODULE_COMMIT` and `artifacts.lock` from the new upstream release.
- **`ejbca-ce`:** regenerate `APK_LOCK` with the command in its `versions.env`.
- **`postgis-cloudnative-pg`** has no upstream git release. Change the `postgres-cloudnative-pg` base tag and the `*_PKG` lines, then run `make pin`.
- **Wolfi lock files** (`packages.lock`): the refresh steps are in the image's README.

### Automated update PRs (Renovate)

[`renovate.json`](renovate.json) makes [Renovate](https://docs.renovatebot.com/) open a pull request when a new upstream release, JDBC driver or GitHub Action version comes out. It reads the `# renovate:` comment above each tracked line in `versions.env`. To track another value, add the same kind of comment above it.

Renovate only changes the version line. CI fails that PR at `make check-versions` until someone runs `make bump IMAGE=<name>`, updates any checksums and pushes to the PR branch. That way an upgrade never merges with a commit or checksum from the old release.

Install the [Renovate GitHub app](https://github.com/apps/renovate) on the repo, or run Renovate in your own CI. Dependabot can't read `versions.env`, so use it only for GitHub Actions, if at all. Base image digests are specific to your Chainguard org and aren't tracked by either tool: run `make pin` on a schedule (monthly, say) and commit the result.

## Continuous integration

[`.github/workflows/build.yml`](.github/workflows/build.yml) runs on pushes to `main`, on pull requests and on demand. It builds every image, runs the image checks (`make test SKIP_CLUSTER=1`) and uploads the SBOMs. It signs in to Chainguard with an assumable identity (GitHub OIDC), so no long-lived secret is stored.

One-time setup:

```sh
chainctl iam identities create github <repo-name>-ci \
  --github-repo=<owner>/<repo> --github-ref=refs/heads/main \
  --parent=<your-chainguard-org> --role=registry.pull
```

Add these under Settings → Secrets and variables → Actions → **Variables**:
- `CHAINGUARD_IDENTITY`: the ID the command prints.
- `CG_ORG`: your Chainguard org.
- `IMAGE_SYNCER` and `CUSTOM_IMAGE_BUILDER` (recommended): your org's signing identities. With these set, signature checks don't need the identity to have IAM read access. See [docs/NETWORK.md, section 6](docs/NETWORK.md#6-signature-verification).

`--github-ref` limits the identity to `main`. Pull-request runs need their own identity, or drop `--github-ref`. Run the workflow manually with **pin** ticked to build against the latest base digests without committing them.

## Repository layout

```
Makefile, config.example.mk   commands and settings
renovate.json                 automated update PRs
.github/workflows/build.yml   CI: build, image checks, SBOMs
images/<name>/                Dockerfile, versions.env (versions, pins, checksums), test.sh, README.md
tools/, scripts/              the tools container and the helper scripts behind the make targets
docs/NETWORK.md               building inside a corporate network
docs/REFERENCE.md             all settings, conventions, troubleshooting
docs/SUMMARY.md               results: sizes, CVE counts, known issues
```

Each `images/<name>/README.md` describes that image: the upstream source, its bases, how it differs from upstream, and how to run it.
