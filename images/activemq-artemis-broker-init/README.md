# activemq-artemis-broker-init

The arkmq-org broker init image, rebuilt on Chainguard. It's a drop-in replacement for `quay.io/arkmq-org/arkmq-org-broker-init` (formerly `activemq-artemis-broker-init`). The ActiveMQ Artemis operator runs it as the broker pod's init container: it creates the broker instance (`launch.sh nostart`), renders address settings with yacfg, and runs the security and custom-config scripts.

| | |
|---|---|
| Upstream | `arkmq-org/activemq-artemis-broker-init-image` release `3.0.7`, commit `bd1d7c70`. Quay also tags this image `artemis.2.57.0`. |
| yacfg | `arkmq-org/yacfg` at `0467611b` (tag `v0.9.5`, package version 0.9.3), the commit upstream pins |
| Licence | Apache-2.0 |
| Base | our [`activemq-artemis-broker-kubernetes`](../activemq-artemis-broker-kubernetes) image, pinned by platform manifest digest |
| Builder | `cgr.dev/${CG_ORG}/python:3.14.10-dev` (yacfg wheel) |
| Python | Wolfi `python-3.14`, `py3.14-jinja2` 3.1.6 and `py3.14-pyyaml` 6.0.3 ([`packages.lock`](packages.lock)) |
| User / workdir | `185:0`, `/tmp/remote_source/app` (same as upstream) |
| Command | inherited from the broker image: `["/opt/amq/bin/launch.sh", "start"]` |

## How it's built

- **Builder stage** (`python:3.14.10-dev`):
  - fetches the init repo and yacfg by commit;
  - builds a yacfg wheel with `pip wheel --no-deps --no-build-isolation`, using Wolfi's `py3.14-poetry-core` as the backend, so no PyPI access is needed;
  - stages `script/` as `/opt/amq-broker/script`, root-owned like upstream's `ADD`.
- **Runtime stage** (our broker image, which contains no apk):
  - the builder's `apk` runs from a bind mount with `--root /` and installs the pinned packages, so this image's apk database and SBOM stay accurate;
  - `pip --no-index --no-deps` installs our wheel the same way;
  - neither apk nor pip ends up in the image.
- **Reproducible output**: `.pyc` files are hash-based (`SOURCE_DATE_EPOCH`), and `make repro` gives the same digest.

[`build.mk`](build.mk) makes image 3 available to the `docker-container` builder:
- it unpacks `dist/activemq-artemis-broker-kubernetes.oci.tar` into an OCI layout;
- it reads the layout's platform digest from the tarball (and, if `BROKER_DIGEST_<arch>` is set, checks it matches);
- it passes the layout as `--build-context broker=oci-layout://…@<digest>`.

Build image 3 first.

## Build and test

```sh
make build IMAGE=activemq-artemis-broker-kubernetes CG_ORG=<org>   # first
make build IMAGE=activemq-artemis-broker-init CG_ORG=<org>
make test  IMAGE=activemq-artemis-broker-init CG_ORG=<org>          # SKIP_CLUSTER=1, COMPARE_UPSTREAM=0, KEEP=1
make scan sbom repro IMAGE=activemq-artemis-broker-init CG_ORG=<org>
```

`test.sh` covers:
- **Image checks**: user, workdir, env and labels; no apk, git or pip; no yacfg source in the image; the Python stack versions.
- **yacfg**: renders the operator's profile (`artemis/2.21.0/default_with_user_address_settings.yaml.jinja2`) from a sample tune file. All 9 output files are byte-identical to the upstream image's, which uses jinja2 2.11.3 and PyYAML 5.4.1.
- **Upstream's `security_config_test.py`**: passes, 7/7.
- **Cluster** (OrbStack, `artemis` lock):
  - our operator, broker and init images through the operator's `test.sh`: ActiveMQArtemis Ready and broker active;
  - a patch adding `addressSettings`, which makes the init container run yacfg;
  - checks that the pod's `broker.xml` carries the setting;
  - 50 messages through the operator-managed broker.

## Deviations from upstream

| Area | Upstream | Here | Why |
|---|---|---|---|
| Python | UBI 3.9; RHEL jinja2 2.11.3, PyYAML 5.4.1, MarkupSafe 1.1.1 | Wolfi 3.14; jinja2 3.1.6, PyYAML 6.0.3, MarkupSafe 3.0.4 | Maintained, CVE-patched packages. yacfg's metadata pins `jinja2<=2.11.3` and `PyYAML==5.4.1`, so it's installed with `--no-deps`. Its code only uses `yaml.SafeLoader` and core jinja2 APIs, and its output is byte-identical to upstream's. |
| yacfg install | `setup.py install` (egg in `/usr/local/lib/python3.9`, scripts in `/usr/local/bin`) | wheel in the system site-packages, scripts `/usr/bin/yacfg` and `/usr/bin/yacfg-batch` | `pip wheel` from a pinned commit. `yacfg` is still on `PATH` for the operator. |
| git and source | git installed; yacfg source and `.git` left in `/tmp/remote_source/app` | no git or source; `/tmp/remote_source/app` is an empty 0775 directory | Minimal runtime. `WORKDIR` and `REMOTE_SOURCE_URL` are kept. |
| Base | upstream broker-kubernetes 3.0.7 | our broker image 3.0.7 | See image 3's README for its own deviations. |

## Notes

- **CVEs.** Everything except one finding is inherited from image 3: jars pinned upstream, plus glibc from the pinned base digest. The other is a `python-3.14` High, for which no fix is available yet.
- **Multi-arch.** `make build` works on amd64 and arm64: it uses the broker image built on the same machine. `make multiarch` for this image would need a multi-platform broker layout and isn't wired up.
- **No FIPS variant.** Not built; Chainguard's FIPS builders (`go-fips`, FIPS JDK/JRE) are the starting point if one is needed.
