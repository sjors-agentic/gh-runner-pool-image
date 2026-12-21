# Engineering

## Stack

- `image/Containerfile`: the runner image, on `docker.io/myoung34/github-runner:ubuntu-noble`, pinned by digest.
- `image/mise.toml`: the toolchain that `mise install --system` bakes into the image.
- `scripts/*.sh`: Bash 5 scripts that build, smoke-test, scan and publish the image with podman.
- `.github/workflows/ci.yml`: the one workflow, on GitHub-hosted `ubuntu-latest`. `.github/ci-lanes.yml` says which jobs a change runs: the image build for every path except known non-inputs such as documentation.
- `Taskfile.yml`: `task lint`, which the shared lint workflow runs.
- `mise.toml`: the CI tools (Task, actionlint, hadolint, shellcheck, zizmor, Trivy), installed with `jdx/mise-action`.
- `renovate.json`: extends the shared preset `github>sjors-agentic/ci-workflows//renovate/default`.

## Layout

`image/` is the build context and holds only what the image build reads. The scripts and the workflow read `image/`, never the other way.

## Standards and departures

- Podman, not Docker buildx, builds the image. The smoke test needs podman's `--userns=keep-id:uid=1001,gid=1001`, which the pool hosts use. The build uses `--format docker`, because the OCI format drops `SHELL`.
- The Trivy scan does not fail the build. The base image carries findings without a fix, and the weekly build must publish.
- `.hadolint.yaml` ignores five rules, each with its reason in that file.
- The workflow does not route through `meabed/select-runner`. The pool runs this image, so the image builds on hosted runners.

## Build, test and lint

```sh
mise install
task lint && actionlint && zizmor --offline .github/workflows
scripts/build.sh localhost/gh-runner-pool-image:dev   # x86-64 Linux, podman 4.3 or later
scripts/smoke-test.sh localhost/gh-runner-pool-image:dev
scripts/scan.sh localhost/gh-runner-pool-image:dev scan
```
