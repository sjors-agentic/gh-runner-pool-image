#!/usr/bin/env bash
# scripts/publish.sh <image-ref> <repository>: push the image as
# <repository>:<YYYY-MM-DD>, :sha-<commit> and :latest, and print its digest.
#
# Hosts pull by digest, never by tag. With GITHUB_OUTPUT set, it also writes
# digest=sha256:... there for the attestation step. Needs a podman login first.
set -euo pipefail
[[ $# == 2 ]] || { echo "usage: $0 <image-ref> <repository>" >&2; exit 2; }
image=$1
repo=$2
podman=${PODMAN:-podman}
revision=${GITHUB_SHA:-$(git rev-parse HEAD)}
digestfile=$(mktemp)
trap 'rm -f "$digestfile"' EXIT

tags=("sha-${revision:0:7}" "$(date -u +%Y-%m-%d)" latest)
"$podman" push --digestfile "$digestfile" "$image" "docker://$repo:${tags[0]}"
for t in "${tags[@]:1}"; do
  "$podman" push "$image" "docker://$repo:$t"
done
digest=$(<"$digestfile")
[[ $digest == sha256:* ]] || { echo "publish: bad digest '$digest'" >&2; exit 1; }

echo "digest=$digest" >> "${GITHUB_OUTPUT:-/dev/null}"
{
  echo "### Published $repo"
  echo
  echo "- Digest: \`$digest\`"
  echo "- Tags: ${tags[*]}"
  echo "- Pull: \`podman pull $repo@$digest\`"
} | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
