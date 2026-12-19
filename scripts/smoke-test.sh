#!/usr/bin/env bash
# scripts/smoke-test.sh <image-ref>: start the image as the pool hosts do and check
# the job user, sudo and the main tools. Exits non-zero on the first failed check.
#
# The user flags are those of the host's bin/ghr-run: keep-id maps the job user,
# runner (uid 1001, gid 1001), to the user that runs podman.
set -euo pipefail
[[ $# == 1 ]] || { echo "usage: $0 <image-ref>" >&2; exit 2; }
podman=${PODMAN:-podman}

# shellcheck disable=SC2016 # expands in the container
"$podman" run --rm --pull=never --userns=keep-id:uid=1001,gid=1001 --user runner \
  --entrypoint bash "$1" -c '
    . /etc/profile.d/gh-runner-pool.sh
    set -euo pipefail
    # Runs one check and prints its output; set -e stops at the first failure.
    check() { local out; out=$("$@" 2>&1); printf "smoke: %s: %s\n" "$1" "$(head -n1 <<<"$out")"; }
    [[ $(id -u) == 1001 && $(id -g) == 1001 ]] || { echo "smoke: wrong user: $(id)" >&2; exit 1; }
    check id
    check sudo -n true
    check mise --version
    check node --version
    check cargo --version
    check git --version
    # Hosted ubuntu-24.04 ships git from ppa:git-core/ppa; noble itself has 2.43,
    # and tests that read git with hardening need 2.45 or newer.
    git_version=$(git --version | awk "{print \$3}")
    [[ $(printf "%s\n2.45\n" "$git_version" | sort -V | head -n1) == 2.45 ]] \
      || { echo "smoke: git $git_version is older than 2.45" >&2; exit 1; }
    check uv --version
    check google-chrome --version
    chrome=$(readlink -f "$(command -v google-chrome)")
    deps=$(ldd "$chrome")
    missing=$(grep "not found" <<<"$deps" || true)
    [[ -z $missing ]] || { echo "smoke: $chrome misses libraries: $missing" >&2; exit 1; }
    echo "smoke: ldd $chrome: no missing libraries"
    d=$(mktemp -d)
    check setfacl -m u:1001:rwx "$d"
    getfacl -cpn "$d" | grep -qx "user:1001:rwx"
    rm -r "$d"
    echo "smoke: all checks passed"
  '
