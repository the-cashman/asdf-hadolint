#!/usr/bin/env bash

set -euo pipefail

GH_REPO="https://github.com/hadolint/hadolint"
TOOL_NAME="hadolint"
TOOL_TEST="hadolint --version"

fail() {
  echo -e "asdf-$TOOL_NAME: $*"
  exit 1
}

curl_opts=(-fsSL)

# NOTE: You might want to remove this if hadolint is not hosted on GitHub releases.
if [ -n "${GITHUB_API_TOKEN:-}" ]; then
  curl_opts=("${curl_opts[@]}" -H "Authorization: token $GITHUB_API_TOKEN")
fi

sort_versions() {
  sed 'h; s/[+-]/./g; s/.p\([[:digit:]]\)/.z\1/; s/$/.z/; G; s/\n/ /' |
    LC_ALL=C sort -t. -k 1,1 -k 2,2n -k 3,3n -k 4,4n -k 5,5n | awk '{print $2}'
}

list_github_tags() {
  git ls-remote --tags --refs "$GH_REPO" |
    grep -o 'refs/tags/.*' | cut -d/ -f3- |
    sed 's/^v//'
}

list_all_versions() {
  list_github_tags
}

# The first release naming assets `hadolint-<lowercase os>-<arch>` (e.g. hadolint-macos-arm64). Everything before
# it names them `hadolint-<Capitalized os>-<arch>` (e.g. hadolint-Darwin-x86_64), and ships no macOS arm64 build
# at all. v2.13.0 published no assets, so the boundary is v2.13.1.
LOWERCASE_ASSETS_SINCE="2.13.1"

# True when $1 is at least $2, comparing as dotted version numbers rather than strings, so 2.9.0 sorts below 2.13.1.
version_at_least() {
  [ "$(printf '%s\n%s\n' "$2" "$1" | sort_versions | head -n1)" = "$2" ]
}

# Verifies $1 against the `.sha256` asset published alongside it. Skipped, with a warning rather than a failure,
# for a release predating those files or on a host with no sha256 tool: an unverified install is what this plugin
# did for every version before, so refusing one here would break installs that used to work.
verify_checksum() {
  local filename="$1" url="$2" expected actual sum_file
  sum_file="$(mktemp)"

  if ! curl "${curl_opts[@]}" -o "$sum_file" "${url}.sha256" 2>/dev/null; then
    echo "* No published checksum for this release; skipping verification."
    rm -f "$sum_file"
    return 0
  fi

  # The published file is `<sha256>  <asset name>`; take the digest alone.
  expected="$(cut -d' ' -f1 <"$sum_file")"
  rm -f "$sum_file"

  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum "$filename" | cut -d' ' -f1)"
  elif command -v shasum >/dev/null 2>&1; then
    actual="$(shasum -a 256 "$filename" | cut -d' ' -f1)"
  else
    echo "* Neither sha256sum nor shasum found; skipping verification."
    return 0
  fi

  [ "$actual" = "$expected" ] || fail "Checksum mismatch for $url\n  expected $expected\n  actual   $actual"
  echo "* Checksum verified."
}

download_release() {
  local version filename uname_s uname_m os arch url
  version="$1"
  filename="$2"

  uname_s="$(uname -s)"
  uname_m="$(uname -m)"

  case "$uname_s" in
    Darwin) os="Darwin" ;;
    Linux) os="Linux" ;;
    *) fail "OS not supported: $uname_s" ;;
  esac

  case "$uname_m" in
    x86_64) arch="x86_64" ;;
    aarch64) arch="arm64" ;;
    armv8l) arch="arm64" ;;
    arm64) arch="arm64" ;;
    *) fail "Architecture not supported: $uname_m" ;;
  esac

  if version_at_least "$version" "$LOWERCASE_ASSETS_SINCE"; then
    os="$(echo "$os" | tr '[:upper:]' '[:lower:]')"
    [[ $os == "darwin" ]] && os="macos"
  elif [[ $os == "Darwin" ]]; then
    # No macOS arm64 build exists this far back, so an Apple Silicon host takes the x86_64 one and needs Rosetta 2
    # to run it. Prefer $LOWERCASE_ASSETS_SINCE or newer there.
    arch="x86_64"
  fi

  url="$GH_REPO/releases/download/v${version}/hadolint-${os}-${arch}"

  echo "* Downloading $TOOL_NAME release $version..."
  curl "${curl_opts[@]}" -o "$filename" -C - "$url" || fail "Could not download $url"
  verify_checksum "$filename" "$url"
}

install_version() {
  local install_type="$1"
  local version="$2"
  local install_path="${3%/bin}/bin"

  if [ "$install_type" != "version" ]; then
    fail "asdf-$TOOL_NAME supports release installs only"
  fi

  (
    mkdir -p "$install_path"
    cp -r "$ASDF_DOWNLOAD_PATH"/* "$install_path"

    # Asert hadolint executable exists.
    local tool_cmd
    tool_cmd="$(echo "$TOOL_TEST" | cut -d' ' -f1)"
    test -x "$install_path/$tool_cmd" || fail "Expected $install_path/$tool_cmd to be executable."

    echo "$TOOL_NAME $version installation was successful!"
  ) || (
    rm -rf "$install_path"
    fail "An error ocurred while installing $TOOL_NAME $version."
  )
}
