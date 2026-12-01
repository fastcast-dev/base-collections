#!/usr/bin/env bash
# Re-resolve each BASE_* tag in images/<name>/versions.env to its current digest in CG_ORG,
# then rewrite the digest in versions.env and the Dockerfile. Tags are left alone; choosing a
# newer tag is a deliberate edit. Run verify-bases and test afterwards.
set -euo pipefail

dir="images/${1:?usage: update-pins.sh <image>}"
: "${CG_ORG:?set CG_ORG}"

grep -E '^BASE_[A-Z0-9_]+=' "$dir/versions.env" | while IFS='=' read -r key ref; do
  repo_tag="${ref%@*}"; old="${ref#*@}"
  # The host's docker resolves the digest with its own registry credentials (and mirror).
  new=$(docker buildx imagetools inspect "${CG_REGISTRY:-cgr.dev}/$CG_ORG/$repo_tag" --format '{{.Manifest.Digest}}' </dev/null)
  if [[ "$new" == "$old" ]]; then
    echo "$key $repo_tag unchanged"
  else
    sed -i.bak "s/${old}/${new}/g" "$dir/versions.env" "$dir/Dockerfile"
    rm -f "$dir/versions.env.bak" "$dir/Dockerfile.bak"
    echo "$key $repo_tag ${old:7:12} -> ${new:7:12}"
  fi
done
"$(dirname "$0")/check-pins.sh" "${dir#images/}"
