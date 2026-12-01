#!/usr/bin/env bash
# Keep UPSTREAM_COMMIT and SOURCE_DATE_EPOCH in step with UPSTREAM_VERSION.
#
#   upstream.sh check <image>   fail if UPSTREAM_COMMIT is not the commit of tag UPSTREAM_TAG
#   upstream.sh bump  <image>   rewrite UPSTREAM_COMMIT, SOURCE_DATE_EPOCH and the UPSTREAM_IMAGE
#                               tag in versions.env from tag UPSTREAM_TAG
#
# UPSTREAM_TAG is the git tag for UPSTREAM_VERSION, e.g. r${UPSTREAM_VERSION}. Images without
# one (postgis-cloudnative-pg, which isn't built from an upstream release) are skipped.
set -euo pipefail

mode="${1:?usage: upstream.sh check|bump <image>}"
image="${2:?usage: upstream.sh check|bump <image>}"
env="images/$image/versions.env"
[[ -f "$env" ]] || { echo "no such image: $image" >&2; exit 1; }

get() { sed -nE "s/^$1=(.*)/\1/p" "$env" | head -1; }
repo=$(get UPSTREAM_REPO)
version=$(get UPSTREAM_VERSION)
tag=$(get UPSTREAM_TAG)
commit=$(get UPSTREAM_COMMIT)
[[ -n "$tag" ]] || { echo "$image: no UPSTREAM_TAG, skipped"; exit 0; }
tag="${tag//\$\{UPSTREAM_VERSION\}/$version}"

# The commit the tag points at (an annotated tag's ^{} entry is its commit).
refs=$(git ls-remote "$repo" "refs/tags/$tag" "refs/tags/$tag^{}")
want=$(awk '/\^\{\}$/{print $1}' <<<"$refs")
[[ -n "$want" ]] || want=$(awk '{print $1}' <<<"$refs" | head -1)
[[ -n "$want" ]] || { echo "$image: tag $tag not found in $repo" >&2; exit 1; }

if [[ "$mode" == check ]]; then
  if [[ "$want" == "$commit" ]]; then
    echo "$image: $version = $tag = $commit"
  else
    echo "$image: UPSTREAM_COMMIT $commit is not tag $tag ($want). Run: make bump IMAGE=$image" >&2
    exit 1
  fi
  exit 0
fi
[[ "$mode" == bump ]] || { echo "unknown mode: $mode" >&2; exit 1; }

# Commit timestamp, from a shallow, blobless fetch of just that commit.
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
git -C "$work" init -q
git -C "$work" fetch -q --depth 1 --filter=blob:none "$repo" "$want"
epoch=$(git -C "$work" log -1 --format=%ct FETCH_HEAD)

sed -i.bak -E \
  -e "s/^UPSTREAM_COMMIT=.*/UPSTREAM_COMMIT=$want/" \
  -e "s/^SOURCE_DATE_EPOCH=.*/SOURCE_DATE_EPOCH=$epoch/" \
  -e "s/^(UPSTREAM_IMAGE=[^@]*:)[^:@]+$/\1$version/" \
  "$env"
rm -f "$env.bak"
echo "$image: $version -> commit $want, SOURCE_DATE_EPOCH $epoch"
