#!/usr/bin/env bash
# scripts/scan.sh <image-ref> <out-dir>: scan the image with Trivy and write an SBOM.
# scripts/scan.sh --fetch-db: only download the Trivy vulnerability and Java databases, so a
# later scan reads them from the cache. CI runs it while the image builds.
#
# Writes to <out-dir>:
#   trivy.json            the full Trivy report, every package included
#   sbom.spdx.json        the SBOM (SPDX), converted from that report
#   trivy-high-critical.txt  HIGH and CRITICAL findings as a table
#   summary.md            findings per severity, also appended to the job summary
# The scan reports and never fails the build: the base image always carries
# findings without a fix, and a weekly build must still publish.
set -euo pipefail
if [[ ${1:-} == --fetch-db && $# == 1 ]]; then
	# A bare `wait` returns zero whatever the children did, so wait on each PID: a failed
	# download fails the script, and a later scan never runs on a half-fetched cache.
	trivy image --download-db-only &
	db_pid=$!
	trivy image --download-java-db-only &
	java_db_pid=$!
	status=0
	wait "$db_pid" || {
		echo "scan: the Trivy vulnerability database download failed" >&2
		status=1
	}
	wait "$java_db_pid" || {
		echo "scan: the Trivy Java database download failed" >&2
		status=1
	}
	exit "$status"
fi
[[ $# == 2 ]] || {
	echo "usage: $0 <image-ref> <out-dir> | --fetch-db" >&2; exit 2
}
image=$1
out=$2
podman=${PODMAN:-podman}
mkdir -p "$out"
tar=$(mktemp "${TMPDIR:-/tmp}/image.XXXXXX.tar")
trap 'rm -f "$tar"' EXIT

"$podman" save --format docker-archive -o "$tar" "$image"
trivy --version
trivy image --input "$tar" --scanners vuln --list-all-pkgs --timeout 30m \
	--format json --output "$out/trivy.json"
rm -f "$tar"
trivy convert --format spdx-json --output "$out/sbom.spdx.json" "$out/trivy.json"
trivy convert --format table --severity HIGH,CRITICAL \
	--output "$out/trivy-high-critical.txt" "$out/trivy.json"

# One row per severity: unique (CVE, package) pairs, and how many have a fixed version.
{
	echo "### Trivy: $image"
	echo
	echo "| Severity | Findings | With a fix |"
	echo "| --- | --- | --- |"
	jq -r '
    [.Results[]? | .Vulnerabilities[]?
      | {id: .VulnerabilityID, pkg: .PkgName, sev: .Severity, fix: ((.FixedVersion // "") != "")}]
    | unique_by([.id, .pkg]) as $v
    | ["CRITICAL", "HIGH", "MEDIUM", "LOW", "UNKNOWN"][] as $s
    | [$v[] | select(.sev == $s)]
    | "| \($s) | \(length) | \([.[] | select(.fix)] | length) |"' "$out/trivy.json"
} >"$out/summary.md"
cat "$out/summary.md"
cat "$out/summary.md" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
