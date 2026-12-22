#!/usr/bin/env bash
# scripts/scan-fetch-db.test.sh: `scan.sh --fetch-db` must fail when either Trivy database
# download fails, and succeed when both succeed. A fake `trivy` stands in for the downloads, so
# the test needs no network.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/scan-fetch-db.XXXXXX")
trap 'rm -rf "$work"' EXIT

mkdir "$work/bin"
# Fails the download named in FAIL_ON (db, java-db, both). The two finish at different times,
# so a script that checks only the first child, only the last, or none, fails one of the cases.
cat >"$work/bin/trivy" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
	"image --download-db-only") name=db; delay=0.1 ;;
	"image --download-java-db-only") name=java-db; delay=0.3 ;;
	*) echo "fake trivy: unexpected arguments: $*" >&2; exit 99 ;;
esac
sleep "$delay"
[[ ${FAIL_ON:-} == both || ${FAIL_ON:-} == "$name" ]] && exit 1
exit 0
FAKE
chmod +x "$work/bin/trivy"

failed=0
expect() { # <label> <expected exit: zero|nonzero> <FAIL_ON value>
	local rc=0
	PATH="$work/bin:$PATH" FAIL_ON=$3 "$here/scan.sh" --fetch-db >/dev/null 2>&1 || rc=$?
	if [[ $2 == zero && $rc != 0 ]] || [[ $2 == nonzero && $rc == 0 ]]; then
		echo "FAIL: $1: exit $rc, expected $2" >&2
		failed=1
	else
		echo "ok: $1 (exit $rc)"
	fi
}

expect "both downloads succeed" zero none
expect "the vulnerability database download fails" nonzero db
expect "the Java database download fails" nonzero java-db
expect "both downloads fail" nonzero both
exit "$failed"
