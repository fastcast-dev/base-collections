# syntax=docker/dockerfile:1
# Tools image for the Makefile and scripts: everything except Docker itself runs in here, so the
# host only needs Docker (plus chainctl for registry tokens). scripts/tools.sh builds it on first
# use, tagged by a checksum of this directory, and runs commands in it.
#
# Packages float with Wolfi (it's tooling, not a shipped image); the base is pinned by digest.
# Behind a mirror, set TOOLS_BASE to the same image through your registry.

# wolfi-base:latest
ARG TOOLS_BASE=cgr.dev/chainguard/wolfi-base@sha256:f451ed0bb366a673c00f8c785c525714aee443096c7e2376b7b98aa0b74c88d7
FROM ${TOOLS_BASE}

RUN apk add --no-cache \
      bash coreutils findutils grep sed gawk diffutils gnutar perl-utils \
      curl jq git openssl \
      crane cosign grype syft \
      helm kubectl-latest kind \
      python-3.14 \
      docker-cli docker-cli-buildx

COPY --chmod=0755 entrypoint.sh /usr/local/bin/tools-entrypoint

ENV HOME=/home/tools \
    DOCKER_CONFIG=/home/tools/.docker \
    IN_TOOLS_CONTAINER=1
ENTRYPOINT ["/usr/local/bin/tools-entrypoint"]
CMD ["bash"]
