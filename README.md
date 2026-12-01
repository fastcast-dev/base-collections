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
.github/workflows/build.yml   CI: build, image checks, SBOMs
images/<name>/                Dockerfile, versions.env (versions, pins, checksums), test.sh, README.md
tools/, scripts/              the tools container and the helper scripts behind the make targets
docs/NETWORK.md               building inside a corporate network
docs/REFERENCE.md             all settings, conventions, troubleshooting
docs/SUMMARY.md               results: sizes, CVE counts, known issues
```

Each `images/<name>/README.md` describes that image: the upstream source, its bases, how it differs from upstream, and how to run it.
