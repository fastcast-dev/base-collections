#!/usr/bin/env bash
# cosign-verify every BASE_* image in images/<name>/versions.env.
#
# Org images (cgr.dev/<org>/...) are signed by the org's catalogue syncer or custom
# image builder identity, issued by https://issuer.enforce.dev. See
# https://www.chainguard.dev/docs/chainguard/containers/security-and-compliance/verifying-chainguard-images-and-metadata-signatures-with-cosign
#
# CG_REGISTRY (default cgr.dev) is where the bases are pulled from, e.g. an Artifactory remote.
# The signatures are read from the same place. IMAGE_SYNCER and CUSTOM_IMAGE_BUILDER (the identity
# UIDPs, without the https://issuer.enforce.dev/ prefix) skip the chainctl lookup, for CI without a
# chainctl session. They are stable per org.
#
# Runs on the host: chainctl looks up the identities, and cosign and jq run in the tools container
# (scripts/tools.sh), with a short-lived cgr.dev token for cosign.
set -euo pipefail

image="${1:?usage: verify-bases.sh <image>}"
: "${CG_ORG:?set CG_ORG}"
registry="${CG_REGISTRY:-cgr.dev}"
tools="$(dirname "$0")/tools.sh"

syncer="${IMAGE_SYNCER:-}"; builder="${CUSTOM_IMAGE_BUILDER:-}"
if [[ -z "$syncer" || -z "$builder" ]]; then
  bindings=$(chainctl iam account-associations describe "$CG_ORG" -o json | "$tools" jq -c '.[].chainguard.service_bindings')
  syncer=$("$tools" jq -r '.CATALOG_SYNCER // .IMAGE_SYNCER // .catalog_syncer // empty' <<<"$bindings")
  builder=$("$tools" jq -r '.APKO_BUILDER // .CUSTOM_IMAGE_BUILDER // .apko_builder // empty' <<<"$bindings")
fi
[[ -n "$syncer" && -n "$builder" ]] || { echo "could not resolve signing identities for $CG_ORG" >&2; exit 1; }

grep -E '^BASE_[A-Z0-9_]+=' "images/$image/versions.env" | cut -d= -f2- | while read -r ref; do
  repo="${ref%%[:@]*}"; digest="${ref#*@}"
  printf '%-60s ' "$registry/$CG_ORG/$repo@${digest:0:19}…"
  # </dev/null: keep the loop's stdin (the list of refs) away from the container.
  signer=$("$tools" --auth cosign verify \
    --certificate-oidc-issuer=https://issuer.enforce.dev \
    --certificate-identity-regexp="^https://issuer.enforce.dev/(${syncer}|${builder})\$" \
    "$registry/$CG_ORG/$repo@$digest" 2>/dev/null </dev/null | "$tools" jq -r '[.[].optional.Subject]|unique|join(",")') \
    || { echo "FAILED"; exit 1; }
  echo "verified ($signer)"
done
