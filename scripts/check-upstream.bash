#!/usr/bin/env bash
# Checks what lib/utils.bash assumes about hadolint's releases against the files that upstream has
# published, for every version and platform. Runs on a schedule, so that a renamed file or a release
# that never came is noticed before users report it.
#
# Set GITHUB_API_TOKEN to avoid GitHub's rate limit for anonymous API requests.

set -euo pipefail

# shellcheck source=../lib/utils.bash
source "$(dirname "$0")/../lib/utils.bash"

problems=0
problem() {
  printf 'PROBLEM: %s\n' "$*"
  problems=$((problems + 1))
}

# Prints the URL of every file in every release.
published_urls() {
  local page=1 urls curl_opts=("${CURL_OPTS[@]}")
  if [ -n "${GITHUB_API_TOKEN:-}" ]; then
    curl_opts+=(--header "Authorization: Bearer $GITHUB_API_TOKEN")
  fi
  while true; do
    urls="$(curl "${curl_opts[@]}" \
      "https://api.github.com/repos/hadolint/hadolint/releases?per_page=100&page=$page" |
      sed -n 's/.*"browser_download_url": *"\([^"]*\)".*/\1/p')" || return 1
    [ -n "$urls" ] || break
    printf '%s\n' "$urls"
    page=$((page + 1))
  done
}

urls="$(published_urls)" || fail "Could not get the releases from GitHub's API"
versions="$(list_all_versions)"
latest_published_version > /dev/null || problem "$GH_REPO/releases/latest doesn't lead to a version"

is_published() {
  grep -qxF "$GH_REPO/releases/download/$1" <<< "$urls"
}

files=0
while read -r version; do
  builds=0
  for platform in "macos arm64" "macos x86_64" "linux arm64" "linux x86_64"; do
    asset="$(asset_name "$version" "${platform% *}" "${platform#* }")" || continue
    builds=$((builds + 1))
    is_published "v$version/$asset" || problem "$version has no $asset"

    checksums="$(checksum_name "$version" "$asset")"
    if [ -n "$checksums" ]; then
      is_published "v$version/$checksums" || problem "$version has no $checksums"
    elif grep -q "/v$version/.*sha256" <<< "$urls"; then
      problem "$version has checksums that the plugin doesn't use"
    fi
  done
  [ "$builds" -gt 0 ] || problem "$version is listed, but has no build for any platform"
  files=$((files + builds))
done <<< "$versions"

# The tag is the eighth part of https://github.com/hadolint/hadolint/releases/download/<tag>/<file>.
while read -r tag; do
  # list_all_versions leaves out a pre-release that is newer than the latest release.
  case "$tag" in
    *-*) continue ;;
  esac
  grep -qxF "${tag#v}" <<< "$versions" || problem "$tag has downloads, but isn't listed"
done < <(cut -d / -f 8 <<< "$urls" | sort -u)

printf 'Checked %s files of %s versions: %s problems\n' \
  "$files" "$(grep -c . <<< "$versions")" "$problems"
[ "$problems" -eq 0 ]
