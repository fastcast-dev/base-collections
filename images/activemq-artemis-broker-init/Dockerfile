# syntax=docker/dockerfile:1
# CG_ORG has no default on purpose: digests are org-specific, so the build must name the org.
# check=skip=InvalidDefaultArgInFrom
#
# arkmq-org broker-init image on top of our broker image (activemq-artemis-broker-kubernetes).
# Build with `make build IMAGE=activemq-artemis-broker-init CG_ORG=<org>`; build.mk supplies the
# "broker" build context.

ARG CG_ORG
# Registry host (and path) serving the Chainguard bases, e.g. an Artifactory remote.
ARG CG_REGISTRY=cgr.dev

# ---- build: yacfg wheel and init scripts -----------------------------------
# python:3.14.10-dev
FROM ${CG_REGISTRY}/${CG_ORG}/python@sha256:b32755456b5912bc04bd499a9adaf92932a6083749469481bf2429a9324048c1 AS build

ARG UPSTREAM_REPO
ARG UPSTREAM_COMMIT
ARG YACFG_REPO
ARG YACFG_COMMIT
ARG SOURCE_DATE_EPOCH

USER root
# poetry-core is yacfg's build backend; taking it from Wolfi means the build needs no PyPI access.
RUN apk add --no-cache git py3.14-poetry-core

RUN set -eu; \
    for spec in "init ${UPSTREAM_REPO} ${UPSTREAM_COMMIT}" "yacfg ${YACFG_REPO} ${YACFG_COMMIT}"; do \
      set -- $spec; \
      git init -q "/src/$1"; \
      git -C "/src/$1" fetch -q --depth 1 "$2" "$3"; \
      git -C "/src/$1" -c advice.detachedHead=false checkout -q FETCH_HEAD; \
      test "$(git -C "/src/$1" rev-parse HEAD)" = "$3"; \
    done

# A wheel, not `setup.py install`. Dependencies come from Wolfi in the runtime stage.
RUN cd /src/yacfg \
 && SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH} pip wheel --no-deps --no-build-isolation --no-cache-dir -w /wheels . \
 && ls /wheels/yacfg-*-py3-none-any.whl

# Same as upstream's `ADD script /opt/amq-broker/script`: root-owned, git file modes.
RUN mkdir -p /out/opt/amq-broker \
 && cp -r /src/init/script /out/opt/amq-broker/script \
 && chown -R 0:0 /out

# ---- runtime: our broker image ----------------------------------------------
FROM broker

ARG UPSTREAM_REPO
ARG UPSTREAM_VERSION
ARG UPSTREAM_COMMIT
ARG UPSTREAM_LICENSE
ARG YACFG_REPO
ARG YACFG_COMMIT
ARG SOURCE_DATE_EPOCH
ARG BASE_NAME
ARG BASE_DIGEST

USER root

# The broker image has no apk, so the builder's apk runs from a bind mount with --root /. That
# records the packages in this image's apk database, which keeps the SBOM accurate, and no package
# manager is left behind. pip runs the same way (--no-index, our wheel only) and is not installed.
# SOURCE_DATE_EPOCH makes the compiled .pyc files hash-based, so they are reproducible.
RUN --mount=type=bind,from=build,source=/,target=/tools \
    --mount=type=bind,source=packages.lock,target=/tmp/packages.lock \
    set -eu; \
    ld=$(ls /tools/usr/lib/ld-linux-*.so.* | head -1); \
    "$ld" --library-path /tools/usr/lib /tools/usr/bin/apk --root / \
      --keys-dir /tools/etc/apk/keys --repositories-file /tools/etc/apk/repositories \
      --no-cache add $(grep -vE '^(#|$)' /tmp/packages.lock); \
    SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH} PYTHONPATH=/tools/usr/lib/python3.14/site-packages \
      python3 -m pip install --no-index --no-deps --no-cache-dir --root-user-action=ignore \
      --disable-pip-version-check /tools/wheels/yacfg-*.whl; \
    rm -rf /var/cache/apk /var/cache/ldconfig/aux-cache; \
    mkdir -p /tmp/remote_source/app; \
    chmod 0775 /tmp/remote_source/app

COPY --from=build /out/opt/amq-broker /opt/amq-broker

LABEL name="arkmq-org/arkmq-org-broker-init" \
      description="ArkMQ Broker Init is a container image for configuring Apache Artemis broker instances in containerized environments" \
      version="${UPSTREAM_VERSION}" \
      org.opencontainers.image.title="activemq-artemis-broker-init" \
      org.opencontainers.image.description="ArkMQ broker-init (yacfg and init scripts) rebuilt on Chainguard" \
      org.opencontainers.image.source="${UPSTREAM_REPO}" \
      org.opencontainers.image.version="${UPSTREAM_VERSION}" \
      org.opencontainers.image.revision="${UPSTREAM_COMMIT}" \
      org.opencontainers.image.licenses="${UPSTREAM_LICENSE}" \
      org.opencontainers.image.base.name="${BASE_NAME}" \
      org.opencontainers.image.base.digest="${BASE_DIGEST}"

# Upstream sets this env var and works in the yacfg checkout. The directory is kept (empty) so
# relative paths behave the same; the source and its .git are not shipped.
ENV REMOTE_SOURCE_URL=${YACFG_REPO}.git#${YACFG_COMMIT}
WORKDIR /tmp/remote_source/app

USER 185:0
