#!/usr/bin/env bats
# bin/download

load helper

# downloads <version> <asset>: bin/download fetches exactly this asset for the current platform.
downloads() {
  rm -rf "$FAKE_RELEASES" "$ASDF_DOWNLOAD_PATH"
  publish "$1" "$2"
  publish "$1" checksums.sha256 "$(sha256_of "$1" "$2") *$2"
  publish "$1" "$2.sha256" "$(sha256_of "$1" "$2") *$2"
  ASDF_INSTALL_VERSION="$1" plugin download
  succeeds
  cmp "$FAKE_RELEASES/v$1/$2" "$ASDF_DOWNLOAD_PATH/hadolint"
}

refuses() {
  ASDF_INSTALL_VERSION="$1" plugin download
  fails_with "$2"
  [ ! -s "$CURL_LOG" ]
}

@test "Linux x86_64" {
  downloads 1.1 hadolint_linux_amd64
  downloads 1.2 hadolint_linux_amd64
  downloads 1.2.2 hadolint_linux_amd64
  downloads 1.2.3-rc1 hadolint-Linux-x86_64
  downloads 1.2.3 hadolint-Linux-x86_64
  downloads 2.9.3 hadolint-Linux-x86_64
  downloads 2.12.1-beta hadolint-Linux-x86_64
  downloads 2.13.1 hadolint-linux-x86_64
  downloads 2.18.0 hadolint-linux-x86_64
  downloads 10.0.0 hadolint-linux-x86_64
}

@test "Linux arm64" {
  FAKE_ARCH=aarch64
  refuses 1.1 "no build for Linux on arm64. Use 2.10.0 or newer"
  refuses 2.9.3 "no build for Linux on arm64. Use 2.10.0 or newer"
  downloads 2.10.0 hadolint-Linux-arm64
  downloads 2.12.1-beta hadolint-Linux-arm64
  downloads 2.13.1 hadolint-linux-arm64
  downloads 2.18.0 hadolint-linux-arm64
}

@test "macOS on Intel" {
  FAKE_OS=Darwin
  downloads 1.1 hadolint_darwin_amd64
  downloads 1.2.2 hadolint_darwin_amd64
  downloads 1.2.3-rc1 hadolint-Darwin-x86_64
  downloads 2.12.1-beta hadolint-Darwin-x86_64
  downloads 2.13.1 hadolint-macos-x86_64
  downloads 2.15.1 hadolint-macos-x86_64
  downloads 2.18.0 hadolint-macos-x86_64
}

@test "macOS on Intel refuses 2.15.0, whose Intel build is for Apple Silicon" {
  FAKE_OS=Darwin
  refuses 2.15.0 "can't run on an Intel Mac"
}

@test "macOS on Apple Silicon" {
  export FAKE_OS=Darwin FAKE_ARCH=arm64
  downloads 2.13.1 hadolint-macos-arm64
  downloads 2.15.0 hadolint-macos-arm64
  downloads 2.18.0 hadolint-macos-arm64
}

@test "macOS on Apple Silicon, in a process that runs in Rosetta 2" {
  export FAKE_OS=Darwin FAKE_ARCH=x86_64 FAKE_APPLE_SILICON=1
  downloads 2.13.1 hadolint-macos-arm64
  downloads 2.15.0 hadolint-macos-arm64
}

# choose_asset <version> <true|false>: the asset for Apple Silicon with or without Rosetta 2.
choose_asset() {
  # shellcheck disable=SC2016
  FAKE_OS=Darwin FAKE_ARCH=arm64 run --separate-stderr /bin/bash -c '
    source "$1/lib/utils.bash"
    with_rosetta="$3"
    rosetta_works() { "$with_rosetta"; }
    choose_asset "$2"
    echo "$ASSET"' bash "$PLUGIN_DIR" "$1" "$2"
}

@test "macOS on Apple Silicon falls back to the Intel build when there is no other" {
  choose_asset 2.12.0 true
  succeeds
  mentions "has no build for Apple Silicon. Using the Intel build"
  [ "${lines[1]}" = "hadolint-Darwin-x86_64" ]
  choose_asset 1.1 true
  [ "${lines[1]}" = "hadolint_darwin_amd64" ]
}

@test "macOS on Apple Silicon without Rosetta 2 explains what to do" {
  choose_asset 2.12.0 false
  fails_with "softwareupdate --install-rosetta"
}

@test "Rosetta 2 is not found on Linux" {
  if [ -x /usr/bin/sw_vers ]; then
    skip "this is a Mac"
  fi
  FAKE_OS=Darwin FAKE_ARCH=arm64 refuses 2.12.0 "softwareupdate --install-rosetta"
}

@test "other platforms are refused" {
  FAKE_OS=FreeBSD refuses 2.18.0 "Unsupported operating system: FreeBSD"
  FAKE_ARCH=riscv64 refuses 2.18.0 "Unsupported architecture: riscv64"
}

@test "a checksums.sha256 file is used from 2.15.0" {
  publish 2.15.0 hadolint-linux-x86_64
  publish 2.15.0 checksums.sha256 "$(printf '%064d *hadolint-linux-arm64\n%s *hadolint-linux-x86_64' \
    0 "$(sha256_of 2.15.0 hadolint-linux-x86_64)")"
  ASDF_INSTALL_VERSION=2.15.0 plugin download
  succeeds
  mentions "Checksum verified"
  [ -x "$ASDF_DOWNLOAD_PATH/hadolint" ]
  [ "$(ls -A "$ASDF_DOWNLOAD_PATH")" = "hadolint" ]
}

@test "a .sha256 file for each asset is used from 2.11.0 to 2.14.0" {
  for version in 2.11.0 2.12.1-beta; do
    publish "$version" hadolint-Linux-x86_64
    publish "$version" hadolint-Linux-x86_64.sha256 \
      "$(sha256_of "$version" hadolint-Linux-x86_64)  hadolint-Linux-x86_64"
    ASDF_INSTALL_VERSION="$version" plugin download
    succeeds
    mentions "Checksum verified"
  done
  publish 2.14.0 hadolint-linux-x86_64
  publish 2.14.0 hadolint-linux-x86_64.sha256 \
    "$(sha256_of 2.14.0 hadolint-linux-x86_64) *hadolint-linux-x86_64"
  ASDF_INSTALL_VERSION=2.14.0 plugin download
  succeeds
  mentions "Checksum verified"
}

@test "shasum is used where there is no sha256sum" {
  publish 2.18.0 hadolint-linux-x86_64
  publish 2.18.0 checksums.sha256 "$(printf '%064d *hadolint-linux-x86_64' 7)"
  mkdir "$BATS_TEST_TMPDIR/tools"
  for tool in awk bash cat chmod cp dirname grep mkdir rm; do
    ln -s "$(command -v "$tool")" "$BATS_TEST_TMPDIR/tools/$tool"
  done
  cat > "$BATS_TEST_TMPDIR/tools/shasum" << 'EOF'
#!/bin/sh
[ "$*" = "-a 256" ] && printf '%064d  -\n' 7
EOF
  chmod +x "$BATS_TEST_TMPDIR/tools/shasum"
  # Only for the plugin, because bats needs more tools.
  ASDF_INSTALL_VERSION=2.18.0 run --separate-stderr \
    env PATH="$PLUGIN_DIR/tests/stubs:$BATS_TEST_TMPDIR/tools" /bin/bash "$PLUGIN_DIR/bin/download"
  succeeds
  mentions "Checksum verified"
}

@test "versions without a checksum say so" {
  publish 2.10.0 hadolint-Linux-x86_64
  ASDF_INSTALL_VERSION=2.10.0 plugin download
  succeeds
  mentions "Upstream published no checksum for hadolint 2.10.0: not verified"
  [ "$(wc -l < "$CURL_LOG")" -eq 1 ]
}

@test "a wrong checksum fails and leaves nothing behind" {
  publish 2.18.0 hadolint-linux-x86_64
  publish 2.18.0 checksums.sha256 "$(printf '%064d *hadolint-linux-x86_64' 0)"
  ASDF_INSTALL_VERSION=2.18.0 plugin download
  fails_with "Checksum mismatch for hadolint-linux-x86_64"
  is_empty_dir "$ASDF_DOWNLOAD_PATH"
}

@test "a missing checksum file or line fails and leaves nothing behind" {
  publish 2.18.0 hadolint-linux-x86_64
  ASDF_INSTALL_VERSION=2.18.0 plugin download
  fails_with "Could not download"
  is_empty_dir "$ASDF_DOWNLOAD_PATH"

  publish 2.18.0 checksums.sha256 "$(printf '%064d *hadolint-linux-x86_64.old' 0)"
  ASDF_INSTALL_VERSION=2.18.0 plugin download
  fails_with "doesn't list hadolint-linux-x86_64"
  is_empty_dir "$ASDF_DOWNLOAD_PATH"
}

@test "a failed download leaves nothing behind" {
  ASDF_INSTALL_VERSION=2.99.0 plugin download
  fails_with "Could not download https://github.com/hadolint/hadolint/releases/download/v2.99.0/hadolint-linux-x86_64"
  is_empty_dir "$ASDF_DOWNLOAD_PATH"

  publish 2.18.0 hadolint-linux-x86_64.broken
  ASDF_INSTALL_VERSION=2.18.0 plugin download
  fails_with "Could not download"
  is_empty_dir "$ASDF_DOWNLOAD_PATH"
}

@test "an empty download fails, also when curl reports success" {
  # 2.10.0 has no checksum that could find this.
  mkdir -p "$FAKE_RELEASES/v2.10.0"
  touch "$FAKE_RELEASES/v2.10.0/hadolint-Linux-x86_64"
  ASDF_INSTALL_VERSION=2.10.0 plugin download
  fails_with "Could not download"
  is_empty_dir "$ASDF_DOWNLOAD_PATH"

  # Not even when there is a file from an earlier download.
  touch "$FAKE_RELEASES/v2.10.0/hadolint-Linux-x86_64.refused"
  echo old > "$ASDF_DOWNLOAD_PATH/hadolint"
  ASDF_INSTALL_VERSION=2.10.0 plugin download
  fails_with "Could not download"
  is_empty_dir "$ASDF_DOWNLOAD_PATH"
}

@test "versions that upstream never published are refused" {
  refuses 1.0 "never published any files"
  refuses 2.16.0 "never published any files"
}

@test "an empty download path is refused" {
  ASDF_DOWNLOAD_PATH="" refuses 2.18.0 "ASDF_DOWNLOAD_PATH or ASDF_INSTALL_PATH is empty"
}

@test "only released versions are accepted" {
  ASDF_INSTALL_TYPE=ref refuses main "Can only install released versions"
  refuses v2.18.0 "Not a hadolint version: 'v2.18.0'"
  refuses ../../2.18.0 "Not a hadolint version"
  refuses "2.18.0; true" "Not a hadolint version"
  refuses "" "Not a hadolint version"
}
