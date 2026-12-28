#!/usr/bin/env bash
# Shared by the scripts in bin/. Has to run on the bash 3.2 and BSD tools that macOS ships, and without
# <<< and <<, for which bash before 5.1 has to write a temporary file.

set -euo pipefail

GH_REPO="https://github.com/hadolint/hadolint"
TOOL_NAME="hadolint"

# --proto keeps redirects on https. The limits stop a connection that hangs, but not within two
# minutes, because a company's proxy can be silent for a while when it scans a file.
CURL_OPTS=(--fail --silent --show-error --proto "=https" --connect-timeout 20
  --speed-limit 1 --speed-time 120)

# Apple's grep reads options from this variable. Colors would end up in the version numbers.
unset GREP_OPTIONS

# Tags that upstream never published a release with files for. scripts/check-upstream.bash fails when
# there is a new one.
UNAVAILABLE_VERSIONS="1.0
1.7.3
1.17.0
2.8.1-armtest
2.8.2-armtest
2.8.3-armtest
2.8.4-armtest
2.8.5-armtest
2.8.6-armtest
2.8.7-armtest
2.13.0-beta
2.13.1-beta
2.16.0"

# The versions this plugin accepts, like 1.2, 2.12.0 and 2.12.1-beta. They become part of URLs.
VERSION_PATTERN='^[0-9]+(\.[0-9]+){1,2}(-[0-9A-Za-z.-]+)?$'

info() {
  printf '* %s\n' "$*"
}

fail() {
  printf 'asdf-%s: %s\n' "$TOOL_NAME" "$*" >&2
  exit 1
}

# version_at_least 2.13.1 2.10.0: compares numbers, so 2.13 is newer than 2.9. Ignores a suffix
# like -beta.
version_at_least() {
  local IFS=. i
  # shellcheck disable=SC2206 # This splits the versions at the dots.
  local -a version=(${1%%-*}) minimum=(${2%%-*})
  for i in 0 1 2; do
    if [ "${version[i]:-0}" -ne "${minimum[i]:-0}" ]; then
      [ "${version[i]:-0}" -gt "${minimum[i]:-0}" ]
      return
    fi
  done
}

# Oldest first, and a pre-release before its release: 1.2, 1.2.3-rc1, 1.2.3, 1.10.0.
sort_versions() {
  awk '{
    split($0, parts, "-")
    split(parts[1], n, ".")
    print n[1] + 0, n[2] + 0, n[3] + 0, (parts[2] == "" ? "~" : parts[2]), $0
  }' | LC_ALL=C sort -k1,1n -k2,2n -k3,3n -k4,4 | awk '{ print $5 }'
}

# The version that github.com/hadolint/hadolint/releases/latest redirects to.
# It is only needed to leave out unpublished versions, so don't wait long for it.
latest_published_version() {
  local url
  url="$(curl "${CURL_OPTS[@]}" --max-time 10 --no-location --head --output /dev/null \
    --write-out '%{redirect_url}' "$GH_REPO/releases/latest" 2> /dev/null)" || return 1
  case "$url" in
    */releases/tag/v*) printf '%s\n' "${url##*/tag/v}" ;;
    *) return 1 ;;
  esac
}

# All versions with something to download, one per line, oldest first.
list_all_versions() {
  local tags versions latest
  # In /, because git fails in a directory with a broken .git file.
  # The limits stop git when the server is silent for 30 seconds.
  tags="$(cd / && GIT_TERMINAL_PROMPT=0 GIT_HTTP_LOW_SPEED_LIMIT=1 GIT_HTTP_LOW_SPEED_TIME=30 \
    git ls-remote --tags --refs "$GH_REPO")" ||
    fail "Could not list the versions in $GH_REPO"
  versions="$(printf '%s\n' "$tags" | sed 's|^.*refs/tags/v||' | grep -E "$VERSION_PATTERN" |
    grep -vxF "$UNAVAILABLE_VERSIONS" | sort_versions)" ||
    fail "Found no versions in $GH_REPO"

  # Upstream publishes the files up to two hours after the tag, or never. Leave out what is newer than
  # the latest published release, including pre-releases. Without that answer, list everything.
  latest="$(latest_published_version)" || latest=""
  printf '%s\n' "$versions" | awk -v latest="$latest" '!done { print } $0 == latest { done = 1 }'
}

# The versions to offer on this machine. On Linux arm64, only those with a build for it. On a Mac, all
# of them, because Rosetta 2 and the version of macOS decide which ones run.
list_versions() {
  local versions version
  detect_platform
  versions="$(list_all_versions)" || exit 1
  for version in $versions; do
    if [ "$OS $ARCH" != "linux arm64" ] || asset_name "$version" "$OS" "$ARCH" > /dev/null; then
      printf '%s\n' "$version"
    fi
  done
}

# The newest version that isn't a pre-release and matches the query, in whole parts: "2.1" finds 2.1.0
# but not 2.18.0, and "2" finds the newest 2.x.
latest_stable_version() {
  local query="$1" versions version latest=""
  # asdf 0.15 and older ask for this when the user gave no query.
  if [ "$query" = "[0-9]" ]; then
    query=""
  fi
  query="${query#v}"
  query="${query%.}"
  versions="$(list_versions)" || exit 1
  for version in $versions; do
    case "$version." in
      *-*) ;;
      "${query:+$query.}"*) latest="$version" ;;
    esac
  done
  [ -n "$latest" ] || fail "No stable version matches '$query'"
  printf '%s\n' "$latest"
}

# Sets OS to macos or linux, and ARCH to x86_64 or arm64.
detect_platform() {
  case "$(uname -s)" in
    Darwin) OS="macos" ;;
    Linux) OS="linux" ;;
    *) fail "Unsupported operating system: $(uname -s). Upstream's builds for macOS and Linux are supported." ;;
  esac
  case "$(uname -m)" in
    x86_64 | amd64) ARCH="x86_64" ;;
    arm64 | aarch64 | armv8l) ARCH="arm64" ;;
    *) fail "Unsupported architecture: $(uname -m). Upstream has builds for x86_64 and arm64." ;;
  esac
  # On Apple Silicon, uname says x86_64 to a process that runs in Rosetta 2.
  if [ "$OS" = macos ] && [ "$(sysctl -n hw.optional.arm64 2> /dev/null)" = 1 ]; then
    ARCH="arm64"
  fi
}

# asset_name 2.18.0 macos arm64: prints the name of the release file, or returns 1 when upstream
# has no build for that platform. The names have changed twice:
#   1.1    to 1.2.2   hadolint_darwin_amd64   hadolint_linux_amd64
#   1.2.3  to 2.12.0  hadolint-Darwin-x86_64  hadolint-Linux-x86_64   hadolint-Linux-arm64 (2.10.0+)
#   2.13.1 and newer  hadolint-macos-x86_64   hadolint-linux-x86_64   the same with arm64
asset_name() {
  local version="$1" os="$2" arch="$3"

  if version_at_least "$version" 2.13.1; then
    printf 'hadolint-%s-%s\n' "$os" "$arch"
    return
  fi

  case "$os $arch" in
    "macos arm64") return 1 ;;
    "linux arm64") version_at_least "$version" 2.10.0 || return 1 ;;
  esac
  if version_at_least "$version" 1.2.3; then
    case "$os" in
      macos) printf 'hadolint-Darwin-%s\n' "$arch" ;;
      linux) printf 'hadolint-Linux-%s\n' "$arch" ;;
    esac
  else
    case "$os" in
      macos) printf 'hadolint_darwin_amd64\n' ;;
      linux) printf 'hadolint_linux_amd64\n' ;;
    esac
  fi
}

# checksum_name 2.18.0 hadolint-linux-arm64: prints the name of the release file that has the
# asset's checksum, or nothing for the versions that were published without checksums.
checksum_name() {
  local version="$1" asset="$2"
  if version_at_least "$version" 2.15.0; then
    printf 'checksums.sha256\n'
  elif version_at_least "$version" 2.11.0; then
    printf '%s.sha256\n' "$asset"
  fi
}

# Sets ASSET to the file to download for this machine.
choose_asset() {
  local version="$1"
  detect_platform
  if ASSET="$(asset_name "$version" "$OS" "$ARCH")"; then
    return
  fi
  [ "$OS" = macos ] || fail "$TOOL_NAME $version has no build for Linux on arm64. Use 2.10.0 or newer."
  info "$TOOL_NAME $version has no build for Apple Silicon. Using the Intel build, which needs Rosetta 2."
  ASSET="$(asset_name "$version" macos x86_64)"
}

# Reads stdin, so that the output never depends on a file name. Prints "<sha256>  -".
sha256() {
  if command -v sha256sum > /dev/null; then
    sha256sum
  elif command -v shasum > /dev/null; then
    shasum -a 256
  else
    fail "Need sha256sum or shasum to verify the download"
  fi
}

# Without awk, which some base images don't have.
verify_checksum() {
  local file="$1" asset="$2" checksums="$3" sum name expected="" actual
  # The lines are "<sha256> *<asset>". The last one may have no newline.
  while read -r sum name || [ -n "$sum" ]; do
    if [ "${name#\*}" = "$asset" ]; then
      expected="$sum"
    fi
  done < "$checksums"
  [ -n "$expected" ] || fail "Upstream's checksum file doesn't list $asset"
  actual="$(sha256 < "$file")"
  actual="${actual%% *}"
  [ "$actual" = "$expected" ] ||
    fail "Checksum mismatch for $asset: expected $expected, got $actual"
  info "Checksum verified"
}

# check_install_request <type> <version> <path>...
check_install_request() {
  local type="$1" version="$2" path
  [ "$type" = "version" ] || fail "Can only install released versions, not a $type"
  [[ $version =~ $VERSION_PATTERN ]] ||
    fail "Not a $TOOL_NAME version: '$version'. Versions look like 2.12.0, without a v."
  # With an empty path, the files would end up in / and /bin.
  for path in "${@:3}"; do
    [ -n "$path" ] || fail "ASDF_DOWNLOAD_PATH or ASDF_INSTALL_PATH is empty"
  done
}

# download <url> <file>
download() {
  local status
  # --fail only stops at a status from 400 on.
  status="$(curl "${CURL_OPTS[@]}" --location --write-out '%{http_code}' --output "$2" "$1")" &&
    [[ $status == 2* ]] && [ -s "$2" ] || fail "Could not download $1"
}

# Downloads the executable to <dir>/hadolint. The caller cleans up after a failure.
download_release() {
  local version="$1" dir="$2" url checksums
  url="$GH_REPO/releases/download/v$version"
  if printf '%s\n' "$UNAVAILABLE_VERSIONS" | grep -xF "$version" > /dev/null; then
    fail "Upstream has a tag for $TOOL_NAME $version, but never published any files for it"
  fi
  choose_asset "$version"

  info "Downloading $TOOL_NAME $version ($ASSET)"
  download "$url/$ASSET" "$dir/$TOOL_NAME"

  checksums="$(checksum_name "$version" "$ASSET")"
  if [ -n "$checksums" ]; then
    download "$url/$checksums" "$dir/checksums"
    verify_checksum "$dir/$TOOL_NAME" "$ASSET" "$dir/checksums"
  else
    info "Upstream published no checksum for $TOOL_NAME $version: not verified"
  fi

  chmod +x "$dir/$TOOL_NAME"
}

# Whether a file starts like an executable for Linux (ELF) or macOS (Mach-O, for one or more CPUs).
is_executable() {
  # shellcheck disable=SC2046 # The number of spaces between the bytes depends on od.
  set -- $(od -A n -t x1 -N 4 "$1")
  case "$*" in
    "7f 45 4c 46" | "cf fa ed fe" | "ca fe ba be") ;;
    *) return 1 ;;
  esac
}

# With the full path, because GNU coreutils has another arch command.
rosetta_works() {
  /usr/bin/arch -x86_64 /usr/bin/true 2> /dev/null
}

# warn_unrunnable <version> <exit status>
warn_unrunnable() {
  local version="$1" status="$2" advice="Try another version."
  detect_platform
  if [ "$OS $ARCH" = "macos arm64" ] && ! version_at_least "$version" 2.13.1 && ! rosetta_works; then
    advice="It needs Rosetta 2. Use 2.13.1 or newer, or run: softwareupdate --install-rosetta"
  elif [ "$OS" = macos ] && [ "$status" -ge 128 ] &&
    version_at_least "$version" 1.2.3 && ! version_at_least "$version" 2.12.1; then
    advice="macOS stops most of upstream's builds from 1.2.3 to 2.12.0, because they are packed with UPX. Use 2.13.1 or newer."
  fi
  info "WARNING: $TOOL_NAME $version is installed, but doesn't run on this machine (exit status $status). $advice" >&2
}

# Installs the executable from the download directory. The caller cleans up after a failure.
install_version() {
  local version="$1" executable="$2/$TOOL_NAME" bin_dir="$3/bin" output status=0
  [ -f "$executable" ] || fail "There is no downloaded $TOOL_NAME in $2"

  # Don't use --version here: 1.1 doesn't have it, and some versions print the wrong number.
  # An empty file or a script can end with status 0, too, because bash runs it.
  output="$("$executable" --help 2>&1 < /dev/null)" || status=$?
  if [ "$status" -eq 0 ]; then
    [ "${output#*Usage: "$TOOL_NAME"}" != "$output" ] || fail "The downloaded file isn't $TOOL_NAME"
  else
    is_executable "$executable" || fail "The downloaded file isn't $TOOL_NAME"
  fi

  if ! mkdir -p "$bin_dir" || ! cp "$executable" "$bin_dir/$TOOL_NAME"; then
    fail "Could not install $TOOL_NAME $version in $bin_dir"
  fi
  info "Installed $TOOL_NAME $version"

  # Only a warning, because "asdf install" has to work for a .tool-versions that other machines share.
  if [ "$status" -ne 0 ]; then
    [ -z "$output" ] || printf '%s\n' "$output" >&2
    warn_unrunnable "$version" "$status"
  fi
}
