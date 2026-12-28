#!/usr/bin/env bash
# Formats the scripts. The style is in .editorconfig.

set -euo pipefail

cd "$(dirname "$0")/.."

shfmt --write .
