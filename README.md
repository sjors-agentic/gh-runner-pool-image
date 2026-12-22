# gh-runner-pool-image

This repository builds the runner image of gh-runner-pool, a pool of self-hosted GitHub Actions runners. The image is [myoung34/github-runner](https://github.com/myoung34/docker-github-actions-runner) (`ubuntu-noble`) plus a system-wide [mise](https://mise.jdx.dev) toolchain, Chrome for Testing and the Ubuntu build libraries that the pool's repositories use.

CI builds `image/Containerfile` on a GitHub-hosted runner and publishes it to `ghcr.io/sjors-agentic/gh-runner-pool-image`.

## Use the image

Pull the image by digest. Each build pushes these tags, and each tag moves to the newest build:

| Tag | Points to |
| --- | --- |
| `sha-<commit>` | The newest build of that commit, 7 hex digits |
| `<YYYY-MM-DD>` | The newest build of that day, UTC |
| `latest` | The newest build |

The pool hosts pull only a pinned digest, never a tag. The `build` workflow's job summary prints the digest of each published build.

To verify the build provenance of a digest, run:

```sh
gh attestation verify oci://ghcr.io/sjors-agentic/gh-runner-pool-image@sha256:<digest> \
  --repo sjors-agentic/gh-runner-pool-image
```

To start the image as the pool hosts do, run:

```sh
podman run --rm -it --userns=keep-id:uid=1001,gid=1001 --user runner \
  --entrypoint bash ghcr.io/sjors-agentic/gh-runner-pool-image@sha256:<digest> -l
```

A login shell reads `/etc/profile.d/gh-runner-pool.sh`, which puts the mise tools on `PATH`. A non-login process must source that file itself. The host's runner wrapper sources it before it starts the runner, so jobs and hooks inherit the `PATH`.

## Job user

Jobs and the runner run as `runner`, as on GitHub-hosted runners:

- uid 1001, gid 1001, `HOME=/home/runner`. The base image has `runner` in gid 121. The image moves the group to gid 1001.
- `/etc/sudoers.d/runner` grants `NOPASSWD: ALL`. A step such as `sudo apt-get install -y musl-tools` works unchanged.
- `runner` owns these directories, so a job installs toolchains and global packages without sudo:
  - the mise installs, `/usr/local/share/mise`
  - the uv Pythons and tools, `/usr/local/share/uv`
  - `RUSTUP_HOME=/home/runner/.rustup` and `CARGO_HOME=/home/runner/.cargo`
  - `COREPACK_HOME`, under `/home/runner/.cache`
  - the tool cache, `/opt/hostedtoolcache`
  - `/actions-runner`

The hosts start each container with `--userns=keep-id:uid=1001,gid=1001`. That user namespace maps `runner` to the host's unprivileged pool user.

## Tools

`mise install --system` installs the tools of `image/mise.toml` (copied to `/etc/mise/config.toml`) into `/usr/local/share/mise/installs`. It uses aqua and core backends. A job's own mise finds those installs and downloads nothing for a matching pin. Where a pool repository pins one of these tools, `image/mise.toml` uses the same version.

| Tool | Version | Source |
| --- | --- | --- |
| Base image | `docker.io/myoung34/github-runner:ubuntu-noble@sha256:bd30ba03a9c499ffbbf85c14273b5293914946bdcf4005b56d7ebd7d54bdf2cc` (Ubuntu 24.04.5, runner 2.339.1) | `BASE_IMAGE` in `image/Containerfile` |
| mise | 2026.12.11 | GitHub release binary, SHA-256 checked (`MISE_VERSION`, `MISE_SHA256`) |
| uv, uvx | 0.13.17 | `aqua:astral-sh/uv`. In the tool cache for setup-uv |
| Python | 3.12.16, 3.13.18 | `uv python install` into `UV_PYTHON_INSTALL_DIR=/usr/local/share/uv/python` (`PYTHON_VERSIONS`). In the tool cache for setup-python. Not on `PATH`: `python3` stays Ubuntu's 3.12.3 |
| checkov | 3.4.15 | `uv tool install` on Python 3.12 (`CHECKOV_VERSION`). `/usr/local/bin/checkov` |
| Node.js | 26.15.0 (on `PATH`), 24.24.0 | `core:node`. Both in the tool cache for setup-node |
| corepack | 0.37.0 | `npm:corepack`: Node 25 and later do not bundle it |
| pnpm | 12.30.1 | corepack shim in `/usr/local/bin` (`PNPM_VERSION`) |
| Bun | 1.4.5 | `core:bun` |
| Biome | 2.6.11 | `aqua:biomejs/biome` |
| Rust | `stable` channel (1.100.1 on 2026-12-18), minimal profile, clippy and rustfmt. The default toolchain | `core:rust` (rustup) |
| Rust, extra | 1.99.0, minimal, clippy and rustfmt | rustup, `RUST_EXTRA_TOOLCHAINS` in `scripts/build.sh` |
| cargo-nextest | 0.9.152 | `aqua:nextest-rs/nextest/cargo-nextest` |
| cargo-binstall | 1.29.0, the version that `taiki-e/install-action` v2.90.19 installs | `aqua:cargo-bins/cargo-binstall` |
| Go | 1.27.5 | `core:go`. In the tool cache for setup-go |
| just | 1.59.0 | `aqua:casey/just` |
| prek | 0.6.1 | `aqua:j178/prek` |
| sccache | 0.21.0 | `aqua:mozilla/sccache` |
| jq | 1.8.2 | `aqua:jqlang/jq` |
| yq | 4.55.1 | `aqua:mikefarah/yq` |
| gh | 2.108.0 | `aqua:cli/cli` |
| actionlint | 1.7.12 | `aqua:rhysd/actionlint` |
| zizmor | 1.33.1 | `aqua:zizmorcore/zizmor` |
| shellcheck | 0.12.0 | `aqua:koalaman/shellcheck` |
| shfmt | 3.15.0 | `aqua:mvdan/sh` |
| gitleaks | 8.30.1 | `aqua:gitleaks/gitleaks` |
| osv-scanner | 2.7.1 | `aqua:google/osv-scanner` |
| trivy | 0.77.0 | `aqua:aquasecurity/trivy` |
| buf | 1.75.0 | `aqua:bufbuild/buf` |
| Terraform | 1.15.1 | `aqua:hashicorp/terraform` |
| Chrome for Testing | 159.0.8154.112, as `google-chrome` on `PATH` and `CHROME_BIN` | Zip from `storage.googleapis.com/chrome-for-testing-public`, SHA-256 checked (`CHROME_VERSION`, `CHROME_SHA256`). Its libraries are Ubuntu packages |
| Ubuntu build packages | build-essential, pkg-config, libssl-dev, protobuf-compiler (protoc 3.21.12), acl, and the libraries of Chrome | apt, from the noble archive at build time |
| git | 2.45 or newer, from `ppa:git-core/ppa` as on hosted runners (noble ships 2.43) | apt. The build pins the PPA key by fingerprint (`GIT_PPA_SIGNER_FPR`), and the smoke test fails below 2.45 |
| Ubuntu Tauri packages | libwebkit2gtk-4.1-dev, libgtk-3-dev, librsvg2-dev, libayatana-appindicator3-dev, patchelf, xvfb | apt, as above |

The variables in the Source column are `ARG`s in `image/Containerfile`. The base image also provides `curl`, `gcc`, `make`, `python3` and `zstd`. Its apt `node`, `jq` and `gh` come after the mise tools on `PATH`.

The image is 7.38 GB: `podman image inspect --format '{{.Size}}'` printed 7377112297 for the build of 2026-12-19.

The apt lists stay in the image, so a job's `sudo apt-get install` of a baked package works without `apt-get update`.

**Rust.** Each build installs the current `stable` release. A job that asks for `stable`, or for 1.99.0, finds it installed. A job that asks for any other version downloads it. The build log prints the resolved stable version.

## Tool cache

The tool cache, `/opt/hostedtoolcache` (`RUNNER_TOOL_CACHE`), links to the baked Node.js, Go, uv and Python installs. It uses the `actions/toolcache` layout: `<tool>/<version>/<arch>` and a `<arch>.complete` marker. `actions/setup-node`, `actions/setup-go`, `actions/setup-python` and `astral-sh/setup-uv` find a matching version there and download nothing. A version spec such as `24`, `lts/*` or `3.13` matches when the image has the newest version that the spec names.

Without a `version` input, setup-uv resolves the latest uv release. That release can be newer than the baked uv.

## Pool caches

The hosts mount per-org caches at `/pool-cache`. The image links cargo's registry and git checkouts (`$CARGO_HOME/registry`, `$CARGO_HOME/git`) into that mount. It also points pnpm's store at `/pool-cache/pnpm-store`, in both `~/.config/pnpm/config.yaml` (pnpm 11 and later) and `~/.config/pnpm/rc` (older pnpm). The host sets the other cache variables, such as `SCCACHE_DIR` and `UV_CACHE_DIR`. Without the mount, those links dangle.

## Layout label

The `gh-runner-pool.layout` label is the job layout that the host's runner wrapper expects:

- layout 1, no label: jobs ran as root.
- layout 2: jobs run as `runner` (uid 1001) with sudo.

A host keeps the image it replaces as a rollback target only when both images have the same layout. Bump the label in `image/Containerfile` with any change that breaks older images under the current host wrapper.

The build also sets these labels:

| Label | Value |
| --- | --- |
| `gh-runner-pool.inputs` | The first 16 hex digits of the SHA-256 of `Containerfile`, `mise.toml` and `RUST_EXTRA_TOOLCHAINS` |
| `gh-runner-pool.base` | The `BASE_IMAGE` reference |
| `org.opencontainers.image.source`, `.revision`, `.created` | This repository, the commit and the build time |

## CI

`.github/workflows/ci.yml` runs these jobs on `ubuntu-latest`. All but `changes`, `build` and `publish` call shared workflows in sjors-agentic/ci-workflows:

| Job | Runs on | Does |
| --- | --- | --- |
| `changes` | every event | the plan of which jobs below this event runs, from `.github/ci-lanes.yml` (the shared `actions/plan`) |
| `lint` | pull requests, merge groups, pushes, the schedule and dispatches | hadolint and shellcheck, through `task lint` |
| `security` | the same | actionlint, the SHA-pin check and `trivy config` on the Containerfile |
| `supply-chain` | the same | osv-scanner and zizmor |
| `secrets-scan` | the same | gitleaks |
| `build` | merge groups, and every pull request except one whose changed files are all known non-inputs (`*.md`, `docs/`, `LICENSE`, `renovate.json`, `.gitleaksignore`, `.markdownlint-cli2.jsonc`, `.typos.toml`); any other path builds | build and smoke test. No push and no write permission. The merge queue, and every pull request except one that changes only known scan exemptions, also run the Trivy scan and the SBOM. The exemptions are the non-inputs above, `image/`, `scripts/build.sh`, `scripts/smoke-test.sh`, `scripts/publish.sh`, `Taskfile.yml`, `.hadolint.yaml`, `.pre-commit-config.yaml` and `AGENTS.md` (the merge queue scans an image change before it merges). Any other path scans, including `.trivyignore`, `scripts/scan.sh`, `mise.toml` and `ci.yml`; a rename counts on both sides, and a file exemption matches the exact file name, so renaming `LICENSE` to `LICENSE/Apache-2.0.txt` scans |
| `publish` | a push to `main`, the Monday schedule and a dispatch on `main` | the steps of `build` with the scan, then a push to GHCR and the build provenance attestation |
| `ci-gate` | every event | passes when every selected job passed and every other job was skipped. It fails on a draft. The one required check is `ci-gate / verdict` |

A pull request that changes only those known non-inputs, such as a docs change, skips `build` and passes the gate on the source checks.

Only `publish` has `packages: write`, `id-token: write` and `attestations: write`.

The scripts in `scripts/` hold the steps:

- `build.sh <ref>` builds `image/` with `podman build --format docker`. The docker format keeps the Containerfile's `SHELL`.
- `smoke-test.sh <ref>` starts the image with the user flags of the pool hosts. It checks uid and gid 1001, `sudo -n true`, mise, node, cargo, git 2.45 or newer, uv, `google-chrome` with no missing `ldd` libraries, and `setfacl`.
- `scan.sh <ref> <dir>` writes the Trivy report, an SPDX SBOM and a findings table. The `scan` artifact of a run that scanned holds them: a merge group, a publish run, and a pull request that changes any path that is not a known scan exemption.
- `verify.sh <ref> [<dir>]` runs the smoke test and, with a directory, the scan at the same time, and fails when either fails. `scan.sh --fetch-db` downloads the Trivy databases only, and fails when either download fails; the `build` job runs it while the image builds and fails the step with it. `task test` checks that with a fake `trivy`.
- `publish.sh <ref> <repository>` pushes the tags and prints the digest.

### Layer cache

This is a trial. `build.sh` takes two optional variables that name a registry repository: `LAYER_CACHE_FROM` reads cached layers (`podman build --cache-from`), `LAYER_CACHE_TO` writes them (`--cache-to`). Both apply to the `cached-layers` stage of `image/Containerfile` only, which `build.sh` builds first with `--target cached-layers`: the pinned base image, the apt packages, Chrome for Testing and the mise binary. The toolchain stage after it (`mise install --system`, which installs Rust `stable`, then uv, checkov, pnpm and the tool cache) is never read from or written to the registry, so a pull request always installs the current Rust `stable`.

`publish` writes `ghcr.io/sjors-agentic/gh-runner-pool-image-cache` from a build that reads no cache: `build.sh` builds and writes the `cached-layers` stage first, then builds the full image. A pull request reads it, logged in to GHCR with a `packages: read` token and no write grant. The merge queue and every published build run cold. A build that fails with a cache option runs again without it.

The cache has no expiry. Its age is the time since the last successful cache write: every push to `main` and the Monday schedule write it before the full build, and the publish goes on when the write fails. The stage holds nothing that floats except the apt archive, which a successful cache write refreshes. No warm build has been compared with a cold one yet: that needs a publish to write the cache first. After the first publish, compare the `build` step of a pull request with a cold one. Remove the `LAYER_CACHE` wiring in `ci.yml`, the two variables in `build.sh` and the `cached-layers` stage name when it saves nothing.

The scan reports findings and does not fail the build. The base image carries findings without a fix, and the weekly build must still publish.

To build and test on an x86-64 Linux host with podman 4.3 or later, run:

```sh
scripts/build.sh localhost/gh-runner-pool-image:dev
scripts/smoke-test.sh localhost/gh-runner-pool-image:dev
```

## Bump versions

Renovate opens PRs for these pins:

- the base image digest in `BASE_IMAGE`
- the tools in `image/mise.toml`, in one PR for minor and patch updates of tools at 1.0 or later (a 0.x minor needs approval on the Dependency Dashboard, and a 0.x patch gets its own PR)
- `PNPM_VERSION` and `CHECKOV_VERSION`
- the actions and the mise version in the workflow, and the CI tools in `mise.toml`

Bump these pins by hand:

- mise: `MISE_VERSION` and `MISE_SHA256`, from the release's `SHASUMS256.txt`.
- Chrome for Testing: `CHROME_VERSION`, from `https://googlechromelabs.github.io/chrome-for-testing/last-known-good-versions.json`. Set `CHROME_SHA256` to the `sha256sum` of that version's `linux64/chrome-linux64.zip`, as fetched at the bump.
- Python: `PYTHON_VERSIONS`. `uv python list --only-downloads` in the image lists the CPython versions that uv offers.
- Node.js 24: the second entry of `node` in `image/mise.toml`. Renovate updates only the first entry of a list.
- extra Rust toolchains: `RUST_EXTRA_TOOLCHAINS` in `scripts/build.sh`.

After a bump, update the [Tools](#tools) table.

## License

Apache-2.0, see [LICENSE](LICENSE). The image contains third-party software under its own licenses.
