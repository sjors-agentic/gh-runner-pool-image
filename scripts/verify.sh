#!/usr/bin/env bash
# scripts/verify.sh <image-ref> [<scan-dir>]: smoke-test the image and, with <scan-dir>,
# scan it. The two run at once: the smoke test runs the image, the scan exports it to an
# archive, and neither waits for the other. The scan log prints after the smoke test, and
# the script fails when either fails.
set -euo pipefail
[[ $# == 1 || $# == 2 ]] || {
	echo "usage: $0 <image-ref> [<scan-dir>]" >&2; exit 2
}
here=$(dirname "$0")
ref=$1
scan_dir=${2:-}

if [[ -z $scan_dir ]]; then
	exec "$here/smoke-test.sh" "$ref"
fi

log=$(mktemp "${TMPDIR:-/tmp}/scan.XXXXXX.log")
trap 'rm -f "$log"' EXIT
"$here/scan.sh" "$ref" "$scan_dir" >"$log" 2>&1 &
scan_pid=$!

smoke=0
"$here/smoke-test.sh" "$ref" || smoke=$?
scan=0
wait "$scan_pid" || scan=$?

echo "::group::scan"
cat "$log"
echo "::endgroup::"
if [[ $smoke != 0 ]]; then
	echo "verify: the smoke test failed (exit $smoke)" >&2
fi
if [[ $scan != 0 ]]; then
	echo "verify: the scan failed (exit $scan)" >&2
fi
[[ $smoke == 0 && $scan == 0 ]]
