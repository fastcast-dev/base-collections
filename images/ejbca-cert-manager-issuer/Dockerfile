# syntax=docker/dockerfile:1
# check=skip=InvalidDefaultArgInFrom
# CG_ORG has no default on purpose: digests are org-specific, so the build must name the org.
#
# Keyfactor ejbca-cert-manager-issuer on Chainguard bases.
# Build with `make build IMAGE=ejbca-cert-manager-issuer CG_ORG=<org>`; values come from versions.env.

ARG CG_ORG
# Registry host (and path) serving the Chainguard bases, e.g. an Artifactory remote.
ARG CG_REGISTRY=cgr.dev

# ---- build ---------------------------------------------------------------
# go:1.27.3-dev
FROM --platform=$BUILDPLATFORM ${CG_REGISTRY}/${CG_ORG}/go@sha256:2bd68861c11e6e26e3b1ee3547432731708f3fff9c7c4aca1a11fec03539b12d AS builder

ARG UPSTREAM_REPO
ARG UPSTREAM_COMMIT
ARG TARGETOS
ARG TARGETARCH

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

# Same build as upstream (CGO off, -a), with three changes:
#  - ./cmd rather than cmd/main.go (the same single file), so Go embeds the module path and
#    vcs.revision in the binary's build info
#  - -trimpath and an empty -buildid, for reproducibility
#  - -s -w, to drop the symbol table
RUN --mount=type=cache,target=/root/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    CGO_ENABLED=0 GOOS=${TARGETOS} GOARCH=${TARGETARCH} \
    go build -a -trimpath -ldflags="-s -w -buildid=" -o /out/manager ./cmd \
 && go version -m /out/manager | grep -q "vcs.revision=${UPSTREAM_COMMIT}"

# ---- runtime -------------------------------------------------------------
# static:latest (static publishes no versioned tags, so the digest is the pin)
FROM ${CG_REGISTRY}/${CG_ORG}/static@sha256:0872f256eebed4b70082cfe9e945e9dc07c733124007f4a43165725abd8c1462

ARG UPSTREAM_REPO
ARG UPSTREAM_VERSION
ARG UPSTREAM_COMMIT
ARG UPSTREAM_LICENSE
ARG BASE_NAME
ARG BASE_DIGEST

LABEL org.opencontainers.image.title="ejbca-cert-manager-issuer" \
      org.opencontainers.image.description="External issuer for cert-manager for EJBCA, rebuilt on Chainguard static" \
      org.opencontainers.image.source="${UPSTREAM_REPO}" \
      org.opencontainers.image.version="${UPSTREAM_VERSION}" \
      org.opencontainers.image.revision="${UPSTREAM_COMMIT}" \
      org.opencontainers.image.licenses="${UPSTREAM_LICENSE}" \
      org.opencontainers.image.base.name="${BASE_NAME}" \
      org.opencontainers.image.base.digest="${BASE_DIGEST}"

WORKDIR /
COPY --from=builder /out/manager /manager
USER 65532:65532

ENTRYPOINT ["/manager"]
