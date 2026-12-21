#!/usr/bin/env bash
# scripts/build.sh <image-ref>: build image/ with podman as <image-ref>.
#
# --format docker keeps the Containerfile's SHELL, which the OCI format drops.
# The gh-runner-pool.inputs label hashes the build inputs (Containerfile, mise.toml,
# RUST_EXTRA_TOOLCHAINS) the same way the host's bin/ghr-build does, so a host can
# tell whether a local build and a pulled image come from the same inputs.
#
# Layer cache (a trial, see README.md): LAYER_CACHE_FROM reads layers from a registry
# repository, LAYER_CACHE_TO writes them there. Both are empty by default. They apply to the
# cached-layers stage of the Containerfile only (base image, apt, Chrome, mise binary), built
# first with --target; the full build then reuses it from local storage. A build that fails
# with a cache option runs once more without it, so a cache problem never fails the build.
set -euo pipefail
[[ $# == 1 ]] || {
	echo "usage: $0 <image-ref>" >&2; exit 2
}
ref=$1
root=$(cd "$(dirname "$0")/.." && pwd)
ctx="$root/image"
# Most pool repos pin Rust 1.99.0; stable comes from image/mise.toml.
: "${RUST_EXTRA_TOOLCHAINS=1.99.0}"
podman=${PODMAN:-podman}

inputs=$({
	cat "$ctx/Containerfile" "$ctx/mise.toml"
	printf '%s' "$RUST_EXTRA_TOOLCHAINS"
} |
	sha256sum | cut -c1-16)
base=$(sed -n 's/^ARG BASE_IMAGE=//p' "$ctx/Containerfile")
revision=${GITHUB_SHA:-$(git -C "$root" rev-parse HEAD)}

echo "build: $ref on base $base (inputs $inputs, revision $revision)"
args=(--format docker
	--build-arg "RUST_EXTRA_TOOLCHAINS=$RUST_EXTRA_TOOLCHAINS"
	--label "gh-runner-pool.inputs=$inputs"
	--label "gh-runner-pool.base=$base"
	--label "org.opencontainers.image.source=https://github.com/sjors-agentic/gh-runner-pool-image"
	--label "org.opencontainers.image.revision=$revision"
	--label "org.opencontainers.image.created=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	--label "org.opencontainers.image.description=Self-hosted GitHub Actions runner image for gh-runner-pool"
	-t "$ref" "$ctx")
cache_from=()
[[ -z ${LAYER_CACHE_FROM:-} ]] || cache_from+=(--cache-from "$LAYER_CACHE_FROM")
cache_stage=("${cache_from[@]}")
[[ -z ${LAYER_CACHE_TO:-} ]] || cache_stage+=(--cache-to "$LAYER_CACHE_TO")
if [[ ${#cache_stage[@]} != 0 ]]; then
	# Only the cached-layers stage touches the registry cache, so no layer of the floating
	# toolchain install is ever read or written. A failure here only leaves the stage to the
	# full build below.
	"$podman" build --format docker --target cached-layers "${cache_stage[@]}" "$ctx" ||
		echo "build: the cached-layers build failed; the full build builds it again" >&2
fi
if [[ ${#cache_from[@]} == 0 ]]; then
	"$podman" build "${args[@]}"
elif ! "$podman" build "${cache_from[@]}" "${args[@]}"; then
	echo "build: the build with the layer cache failed; building again without it" >&2
	"$podman" build "${args[@]}"
fi
