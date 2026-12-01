# syntax=docker/dockerfile:1
# check=skip=InvalidDefaultArgInFrom
# CG_ORG has no default on purpose: digests are org-specific, so the build must name the org.
#
# PostGIS for CloudNativePG: Chainguard postgres-cloudnative-pg plus the Chainguard PostGIS packages.
# Build with `make build IMAGE=postgis-cloudnative-pg CG_ORG=<org>`; values come from versions.env.

ARG CG_ORG
# Registry host (and path) serving the Chainguard bases, e.g. an Artifactory remote.
ARG CG_REGISTRY=cgr.dev

# postgres-cloudnative-pg:18.6
FROM ${CG_REGISTRY}/${CG_ORG}/postgres-cloudnative-pg@sha256:3c939bbc796b919e14c243cd13c4f726929b131b4fb8ebdeeaedaa07b675d024 AS base

# ---- build ---------------------------------------------------------------
# postgres-cloudnative-pg:18.6-dev
FROM ${CG_REGISTRY}/${CG_ORG}/postgres-cloudnative-pg@sha256:5bb6acfb46befcd2b5269c8c71cb39f6ac3ac8717c86d7b37a4176365db4a7a4 AS builder

ARG PG_MAJOR
ARG POSTGIS_VERSION
ARG POSTGIS_PKG
ARG ADDRESS_STANDARDIZER_PKG
ARG GEOS_PKG

USER 0

# Install the packages into a copy of the runtime rootfs with apk --root. That way the runtime's
# apk database records them (scanners and SBOMs see gdal, geos, proj, …), and dependencies the
# base already has aren't duplicated. Packages come from the builder's configured (entitled)
# repositories and keys.
COPY --from=base / /rootfs
RUN apk info --root /rootfs 2>/dev/null | sort > /tmp/before \
 && apk add --root /rootfs --no-cache --no-scripts \
      --repositories-file /etc/apk/repositories --keys-dir /etc/apk/keys \
      "${POSTGIS_PKG}" "${ADDRESS_STANDARDIZER_PKG}" "${GEOS_PKG}" \
 && apk info --root /rootfs 2>/dev/null | sort > /tmp/after \
 && comm -13 /tmp/before /tmp/after > /tmp/added \
 && echo "added $(wc -l < /tmp/added) packages:" && tr '\n' ' ' < /tmp/added && echo

# Copy only the added packages' files, plus the updated apk database, into /delta.
RUN cd /rootfs \
 && for p in $(cat /tmp/added); do apk info --root /rootfs -qL "$p"; done | grep -v '^$' | sort -u > /tmp/files \
 && printf '%s\n' usr/lib/apk/db/installed usr/lib/apk/db/triggers etc/apk/world >> /tmp/files \
 && mkdir /delta && tar -cf - --no-recursion -T /tmp/files 2>/dev/null | tar -xf - -C /delta

# Check that the extensions land where this PostgreSQL looks (pg_config --sharedir and
# --pkglibdir) and are at the expected versions, as upstream's Dockerfile does.
RUN set -eu; \
    ext="$(pg_config --sharedir)/extension"; lib="$(pg_config --pkglibdir)"; \
    check() { grep -q "^default_version = '$2'" "/delta$ext/$1.control" \
      || { echo "ERROR: $1 is not at version $2 in $ext" >&2; exit 1; }; }; \
    check postgis "${POSTGIS_VERSION}"; \
    check postgis_raster "${POSTGIS_VERSION}"; \
    check postgis_topology "${POSTGIS_VERSION}"; \
    check address_standardizer "${POSTGIS_VERSION%.*}"; \
    check address_standardizer_data_us "${POSTGIS_VERSION%.*}"; \
    test -f "/delta$lib/postgis-3.so"; \
    # GEOSSplit is the newest GEOS C API symbol postgis-3.so needs; it's missing if apk picks an old GEOS.
    grep -q GEOSSplit "/rootfs$(dirname /usr/lib/libgeos_c.so.1)/$(readlink /rootfs/usr/lib/libgeos_c.so.1)"; \
    test "$(pg_config --version | awk '{print $2}' | cut -d. -f1)" = "${PG_MAJOR}"

# ---- runtime -------------------------------------------------------------
FROM base

ARG UPSTREAM_REPO
ARG UPSTREAM_VERSION
ARG UPSTREAM_COMMIT
ARG BASE_NAME
ARG BASE_DIGEST

LABEL org.opencontainers.image.title="postgis-cloudnative-pg" \
      org.opencontainers.image.description="PostgreSQL with PostGIS for CloudNativePG, on Chainguard postgres-cloudnative-pg" \
      org.opencontainers.image.source="${UPSTREAM_REPO}" \
      org.opencontainers.image.version="${UPSTREAM_VERSION}" \
      org.opencontainers.image.revision="${UPSTREAM_COMMIT}" \
      org.opencontainers.image.licenses="PostgreSQL AND GPL-2.0-or-later" \
      org.opencontainers.image.base.name="${BASE_NAME}" \
      org.opencontainers.image.base.digest="${BASE_DIGEST}"

COPY --from=builder /delta/ /

# Same UID as the base and upstream (CloudNativePG's default postgresUID is 26).
USER 26
