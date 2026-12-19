# Recipes for this repository's checks. CI calls `just lint` through the shared lint workflow.

set shell := ["bash", "-euo", "pipefail", "-c"]

# List the recipes.
default:
    @just --list

# hadolint and shellcheck. actionlint and zizmor run in the shared security and supply-chain workflows.
lint:
    hadolint image/Containerfile
    shellcheck scripts/*.sh
