#!/usr/bin/env bash
# Checks the scripts and workflows. Needs the tools in .tool-versions.

set -euo pipefail

cd "$(dirname "$0")/.."

shellcheck bin/* lib/*.bash scripts/*.bash tests/*.bash tests/*.bats tests/stubs/*
shfmt --diff .
actionlint
