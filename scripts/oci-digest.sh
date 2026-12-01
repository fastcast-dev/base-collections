#!/usr/bin/env bash
# Print the image manifest digest for one platform inside an OCI layout tarball.
# Usage: oci-digest.sh <file.oci.tar> <os/arch>
set -euo pipefail

tar_file="${1:?usage: oci-digest.sh <file.oci.tar> <os/arch>}"
os="${2%/*}"; arch="${2#*/}"

top=$(tar -xOf "$tar_file" index.json | jq -r '.manifests[0].digest')
media=$(tar -xOf "$tar_file" index.json | jq -r '.manifests[0].mediaType')
if [[ "$media" == *manifest.v1+json || "$media" == *distribution.manifest.v2+json ]]; then
  echo "$top"; exit 0
fi
tar -xOf "$tar_file" "blobs/sha256/${top#sha256:}" \
  | jq -r --arg os "$os" --arg arch "$arch" \
      '.manifests[] | select(.platform.os == $os and .platform.architecture == $arch) | .digest'
