#!/usr/bin/env bash
# scripts/ci-podman-storage.sh: on a GitHub-hosted runner, move rootless podman's
# storage and TMPDIR to /mnt, the larger scratch disk. The image is about 7 GB, and
# the build, the keep-id copy of the smoke test and the scan archive each need room.
# Without a /mnt mount it changes nothing.
set -euo pipefail
if mountpoint -q /mnt; then
  sudo install -d -o "$(id -u)" -g "$(id -g)" /mnt/containers /mnt/tmp
  mkdir -p "$HOME/.config/containers"
  printf '[storage]\ndriver = "overlay"\ngraphroot = "/mnt/containers/storage"\n' \
    > "$HOME/.config/containers/storage.conf"
  echo "TMPDIR=/mnt/tmp" >> "${GITHUB_ENV:-/dev/null}"
fi
podman --version
podman info --format 'storage: {{.Store.GraphRoot}} ({{.Store.GraphDriverName}})'
df -h / /mnt
