#!/usr/bin/env bash
# Installs hadolint with the real asdf on PATH and lints a Dockerfile with it.
#
# Usage: tests/integration.bash <version>...
#   latest    whatever "asdf latest" prints
#   !1.2.3    a version that has to be refused on this machine
#
# Tests the plugin as of the current commit, in a temporary asdf data directory.

set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

export ASDF_DATA_DIR="$work/asdf"
export PATH="$ASDF_DATA_DIR/shims:$PATH"
cd "$work"
printf 'FROM debian\nRUN cd /tmp\n' > Dockerfile

failures=0
failure() {
  printf 'FAILED: %s\n' "$*"
  failures=$((failures + 1))
}

asdf --version
asdf plugin add hadolint "$repo"
asdf list all hadolint > versions
[ "$(wc -l < versions)" -ge 85 ] || failure "asdf list all printed too few versions"
asdf help hadolint

for version in "$@"; do
  printf '\n--- %s\n' "$version"

  if [ "${version#!}" != "$version" ]; then
    version="${version#!}"
    if asdf install hadolint "$version"; then
      failure "$version was installed, but should have been refused"
    elif [ -e "$ASDF_DATA_DIR/installs/hadolint/$version/bin" ]; then
      failure "$version was refused, but left files behind"
    fi
    continue
  fi

  if [ "$version" = latest ]; then
    version="$(asdf latest hadolint)"
  fi
  if ! asdf install hadolint "$version"; then
    failure "$version could not be installed"
    continue
  fi
  # hadolint exits with 1 when it has something to report.
  findings="$(ASDF_HADOLINT_VERSION="$version" hadolint Dockerfile 2>&1)" || true
  case "$findings" in
    *DL3006*) file "$ASDF_DATA_DIR/installs/hadolint/$version/bin/hadolint" | sed 's/.*: //' ;;
    *) failure "$version doesn't lint: $findings" ;;
  esac
done

printf '\n%s failures\n' "$failures"
[ "$failures" -eq 0 ]
