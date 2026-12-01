# syntax=docker/dockerfile:1
# check=skip=InvalidDefaultArgInFrom
# CG_ORG has no default on purpose: digests are org-specific, so the build must name the org.
#
# ArkMQ (ActiveMQ Artemis) broker operator on Chainguard bases.
# Build with `make build IMAGE=activemq-artemis-operator CG_ORG=<org>`; values come from versions.env.

ARG CG_ORG
# Registry host (and path) serving the Chainguard bases, e.g. an Artifactory remote.
ARG CG_REGISTRY=cgr.dev

# ---- build ---------------------------------------------------------------
# go:1.27.3-dev. Not cross-compiled: CGO is on, as upstream, so the build runs on the target platform.
FROM ${CG_REGISTRY}/${CG_ORG}/go@sha256:9e1aaac1527b24ee6d4f6442b4c32371177ebedcfb065b3f883166a686e294d5 AS builder

ARG UPSTREAM_REPO
ARG UPSTREAM_COMMIT
ARG UPSTREAM_MODULE
ARG SOURCE_DATE_EPOCH

WORKDIR /src

# Fetch exactly UPSTREAM_COMMIT and fail if HEAD is anything else.
RUN git init -q . \
 && git remote add origin "${UPSTREAM_REPO}" \
 && git fetch -q --depth 1 origin "${UPSTREAM_COMMIT}" \
 && git -c advice.detachedHead=false checkout -q FETCH_HEAD \
 && test "$(git rev-parse HEAD)" = "${UPSTREAM_COMMIT}"

# Modules are verified against go.sum and sum.golang.org. GOPROXY/GOSUMDB default to Go's own
# defaults and can point at a mirror (e.g. an Artifactory Go remote). An optional netrc secret
# authenticates to it: --secret id=netrc,src=$HOME/.netrc
ARG GOPROXY=https://proxy.golang.org,direct
ARG GOSUMDB=sum.golang.org
RUN --mount=type=cache,target=/root/go/pkg/mod \
    --mount=type=secret,id=netrc,target=/root/.netrc \
    GOPROXY="${GOPROXY}" GOSUMDB="${GOSUMDB}" go mod download && go mod verify

# Same build as upstream (CGO on, -a, BuildTimestamp stamped), with these changes:
#  - BuildTimestamp comes from SOURCE_DATE_EPOCH, not `date`, for reproducibility
#  - `.` rather than main.go (the only file in the root package), so the build info carries vcs.revision
#  - -trimpath, -s -w and an empty -buildid, as for the other Go images here
RUN --mount=type=cache,target=/root/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    ts="$(date -u -d "@${SOURCE_DATE_EPOCH}" '+%Y-%m-%dT%H:%M:%S')" \
 && CGO_ENABLED=1 go build -a -trimpath \
      -ldflags="-s -w -buildid= -X '${UPSTREAM_MODULE}/version.BuildTimestamp=${ts}'" \
      -o /out/activemq-artemis-operator . \
 && go version -m /out/activemq-artemis-operator | grep -q "vcs.revision=${UPSTREAM_COMMIT}"

# Upstream's bin/entrypoint is a shell script that only does `exec ${OPERATOR} $@` (its /etc/passwd
# append can't run under the chart's readOnlyRootFilesystem). The charts and manifests hard-code
# `command: /home/activemq-artemis-operator/bin/entrypoint`, so a symlink to the binary keeps that
# path working with no shell in the image.
RUN mkdir -p /out/home/activemq-artemis-operator/bin \
 && mv /out/activemq-artemis-operator /out/home/activemq-artemis-operator/bin/ \
 && ln -s activemq-artemis-operator /out/home/activemq-artemis-operator/bin/entrypoint \
 && chmod 755 /out/home/activemq-artemis-operator /out/home/activemq-artemis-operator/bin

# ---- runtime -------------------------------------------------------------
# glibc-dynamic:latest (its versioned tags track gcc, so the digest is the pin)
FROM ${CG_REGISTRY}/${CG_ORG}/glibc-dynamic@sha256:c387230a56c597da10d704221edcee29e9815b8597a7f8cf9010c5ad81194333

ARG UPSTREAM_REPO
ARG UPSTREAM_VERSION
ARG UPSTREAM_COMMIT
ARG UPSTREAM_LICENSE
ARG BASE_NAME
ARG BASE_DIGEST

LABEL org.opencontainers.image.title="activemq-artemis-operator" \
      org.opencontainers.image.description="ArkMQ Broker Operator, rebuilt on Chainguard glibc-dynamic" \
      org.opencontainers.image.source="${UPSTREAM_REPO}" \
      org.opencontainers.image.version="${UPSTREAM_VERSION}" \
      org.opencontainers.image.revision="${UPSTREAM_COMMIT}" \
      org.opencontainers.image.licenses="${UPSTREAM_LICENSE}" \
      org.opencontainers.image.base.name="${BASE_NAME}" \
      org.opencontainers.image.base.digest="${BASE_DIGEST}"

# Same names and paths as upstream. USER_UID reflects the UID this image runs as.
ENV BROKER_NAME=activemq-artemis \
    USER_UID=65532 \
    USER_NAME=activemq-artemis-operator \
    USER_HOME=/home/activemq-artemis-operator \
    OPERATOR=/home/activemq-artemis-operator/bin/activemq-artemis-operator

WORKDIR /
COPY --from=builder /out/home/ /home/
USER 65532:65532

# Literal path: upstream's ["${USER_HOME}/bin/entrypoint"] isn't expanded in exec form.
ENTRYPOINT ["/home/activemq-artemis-operator/bin/entrypoint"]
