#!/usr/bin/env bash
# Installs hadolint with the real asdf on PATH and lints a Dockerfile with it.
#
# Usage: tests/integration.bash <version>...
#   latest    whatever "asdf latest" prints
#   !1.2.3    a version that has to be refused on this machine
#   %1.2.3    a version that has to be installed with a warning, and doesn't run on this machine
#
# Tests the plugin as of the current commit, in a temporary asdf data directory.

set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/asdf-hadolint.XXXXXX")"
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
# Linux arm64 has the shortest list.
[ "$(wc -l < versions)" -ge 11 ] || failure "asdf list all printed too few versions"
asdf help hadolint

for version in "$@"; do
  printf '\n--- %s\n' "$version"

  if [ "${version#!}" != "$version" ]; then
    version="${version#!}"
    if asdf install hadolint "$version"; then
      failure "$version was installed, but should have been refused"
    elif [ -n "$(find "$ASDF_DATA_DIR/installs" "$ASDF_DATA_DIR/downloads" -type f)" ]; then
      failure "$version was refused, but left files behind"
    fi
    continue
  fi

  runs=yes
  if [ "${version#%}" != "$version" ]; then
    version="${version#%}"
    runs=no
  elif [ "$version" = latest ]; then
    version="$(asdf latest hadolint)"
  fi
  if ! asdf install hadolint "$version" > output 2>&1; then
    cat output
    failure "$version could not be installed"
    continue
  fi
  cat output
  executable="$ASDF_DATA_DIR/installs/hadolint/$version/bin/hadolint"
  kind="$(file -b "$executable")"
  printf '%s\n' "$kind"
  if [ "$(uname -sm)" = "Darwin arm64" ]; then
    case "$version" in
      1.* | 2.[0-9].* | 2.1[0-2].*) ;; # no build for Apple Silicon yet
      *) [ "${kind%arm64*}" != "$kind" ] || failure "$version isn't the build for Apple Silicon" ;;
    esac
  fi

  # hadolint exits with 1 when it has something to report, and with 128 or more when it is stopped.
  status=0
  findings="$(ASDF_HADOLINT_VERSION="$version" hadolint Dockerfile 2>&1)" || status=$?
  printf 'exit status %s\n' "$status"
  case "$runs $findings" in
    yes*DL3006*) ;;
    yes*) failure "$version doesn't lint: $findings" ;;
    *) [ "$status" -ge 128 ] || failure "$version runs, but shouldn't" ;;
  esac
  case "$runs $(cat output)" in
    yes*WARNING*) failure "$version was installed with a warning" ;;
    yes* | no*WARNING*) ;;
    *) failure "$version was installed without a warning" ;;
  esac

  asdf uninstall hadolint "$version"
  [ ! -e "$executable" ] || failure "$version is still there after asdf uninstall"
done

printf '\n%s failures\n' "$failures"
[ "$failures" -eq 0 ]
