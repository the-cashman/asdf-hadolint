#!/usr/bin/env bats
# bin/install and bin/help.*

load helper

# downloaded <shell command>: puts a fake hadolint in the download directory.
downloaded() {
  mkdir -p "$ASDF_DOWNLOAD_PATH"
  printf '#!/bin/sh\n%s\n' "$1" > "$ASDF_DOWNLOAD_PATH/hadolint"
  chmod +x "$ASDF_DOWNLOAD_PATH/hadolint"
}

@test "install puts a working executable in bin" {
  downloaded 'echo "Usage: hadolint $*"'
  ASDF_INSTALL_VERSION=2.18.0 plugin install
  succeeds
  mentions "Installed hadolint 2.18.0"
  [ "$("$ASDF_INSTALL_PATH/bin/hadolint" Dockerfile)" = "Usage: hadolint Dockerfile" ]
}

@test "install refuses a file that isn't an executable" {
  # bash runs these as scripts, and some of them succeed.
  for content in "" "exit 0" "exit 3" "<html></html>"; do
    downloaded ""
    printf '%s' "$content" > "$ASDF_DOWNLOAD_PATH/hadolint"
    ASDF_INSTALL_VERSION=2.10.0 plugin install
    fails_with "The downloaded file isn't hadolint"
    [ ! -e "$ASDF_INSTALL_PATH" ]
    is_empty_dir "$ASDF_DOWNLOAD_PATH"
  done
}

@test "install only warns about an executable that doesn't run" {
  # The first bytes of an executable for Linux and for macOS, and nothing that could run.
  for magic in '\0177ELF' '\0317\0372\0355\0376' '\0312\0376\0272\0276'; do
    rm -rf "$ASDF_INSTALL_PATH"
    downloaded ""
    printf '%b\0\0\n' "$magic" > "$ASDF_DOWNLOAD_PATH/hadolint"
    ASDF_INSTALL_VERSION=2.12.0 plugin install
    succeeds
    warns "WARNING: hadolint 2.12.0 is installed, but doesn't run on this machine (exit status 1"
    [ -x "$ASDF_INSTALL_PATH/bin/hadolint" ]
  done
}

# explains <system> <version> <exit status> <Rosetta 2: true|false> <text>
explains() {
  # shellcheck disable=SC2016
  FAKE_OS="$1" FAKE_ARCH=arm64 run --separate-stderr /bin/bash -c '
    source "$1/lib/utils.bash"
    with_rosetta="$4"
    rosetta_works() { "$with_rosetta"; }
    warn_unrunnable "$2" "$3"' bash "$PLUGIN_DIR" "$2" "$3" "$4"
  succeeds
  warns "$5"
}

@test "the warning gives the reason when it is known" {
  explains Darwin 1.1 126 false "It needs Rosetta 2. Use 2.13.1 or newer"
  explains Darwin 2.12.0 126 false "It needs Rosetta 2. Use 2.13.1 or newer"
  explains Darwin 1.2.3 137 true "packed with UPX. Use 2.13.1 or newer"
  explains Darwin 2.12.0 139 true "packed with UPX. Use 2.13.1 or newer"
  explains Darwin 2.12.0 126 true "(exit status 126). Try another version"
  explains Darwin 1.2.2 137 true "Try another version"
  explains Darwin 2.12.1-beta 137 true "Try another version"
  explains Darwin 2.18.0 126 false "Try another version"
  explains Linux 1.2.3 139 false "Try another version"
}

@test "Rosetta 2 is not found on Linux" {
  if [ -x /usr/bin/sw_vers ]; then
    skip "this is a Mac"
  fi
  downloaded ""
  printf '\177ELF\0\n' > "$ASDF_DOWNLOAD_PATH/hadolint"
  FAKE_OS=Darwin FAKE_ARCH=arm64 ASDF_INSTALL_VERSION=2.12.0 plugin install
  succeeds
  warns "It needs Rosetta 2"
}

@test "install fails without a download" {
  ASDF_INSTALL_VERSION=2.18.0 plugin install
  fails_with "There is no downloaded hadolint"
  [ ! -e "$ASDF_INSTALL_PATH" ]
}

@test "install fails when it can't write" {
  downloaded 'echo "Usage: hadolint"'
  touch "$ASDF_INSTALL_PATH"
  ASDF_INSTALL_VERSION=2.18.0 plugin install
  fails_with "Could not install hadolint 2.18.0"
}

@test "a failed install removes the install directory" {
  # asdf creates it before it runs the plugin.
  mkdir -p "$ASDF_INSTALL_PATH" "$BATS_TEST_TMPDIR/path"
  downloaded 'exit 1'
  ASDF_INSTALL_VERSION=2.18.0 plugin install
  fails_with "The downloaded file isn't hadolint"
  [ ! -e "$ASDF_INSTALL_PATH" ]

  # A cp that stops half way.
  cat > "$BATS_TEST_TMPDIR/path/cp" << 'EOF'
#!/bin/sh
echo half > "$2"
exit 1
EOF
  chmod +x "$BATS_TEST_TMPDIR/path/cp"
  mkdir -p "$ASDF_INSTALL_PATH"
  downloaded 'echo "Usage: hadolint"'
  PATH="$BATS_TEST_TMPDIR/path:$PATH" ASDF_INSTALL_VERSION=2.18.0 plugin install
  fails_with "Could not install hadolint 2.18.0"
  [ ! -e "$ASDF_INSTALL_PATH" ]

  mkdir -p "$ASDF_INSTALL_PATH"
  ASDF_INSTALL_TYPE=ref ASDF_INSTALL_VERSION=main plugin install
  fails_with "Can only install released versions, not a ref"
  [ ! -e "$ASDF_INSTALL_PATH" ]
}

@test "install refuses empty paths, and removes nothing then" {
  downloaded 'echo "Usage: hadolint"'
  mkdir -p "$ASDF_INSTALL_PATH"
  # The real rm must never see an empty path, so replace it.
  mkdir "$BATS_TEST_TMPDIR/path"
  printf '#!/bin/sh\necho "$@" >> "%s"\n' "$BATS_TEST_TMPDIR/rm.log" > "$BATS_TEST_TMPDIR/path/rm"
  chmod +x "$BATS_TEST_TMPDIR/path/rm"
  PATH="$BATS_TEST_TMPDIR/path:$PATH"
  ASDF_INSTALL_PATH="" ASDF_INSTALL_VERSION=2.18.0 plugin install
  fails_with "ASDF_DOWNLOAD_PATH or ASDF_INSTALL_PATH is empty"
  ASDF_DOWNLOAD_PATH="" ASDF_INSTALL_VERSION=2.18.0 plugin install
  fails_with "ASDF_DOWNLOAD_PATH or ASDF_INSTALL_PATH is empty"
  [ ! -e "$BATS_TEST_TMPDIR/rm.log" ]
}

@test "install only accepts released versions" {
  downloaded 'echo "Usage: hadolint"'
  ASDF_INSTALL_TYPE=ref ASDF_INSTALL_VERSION=main plugin install
  fails_with "Can only install released versions, not a ref"
  [ ! -e "$ASDF_INSTALL_PATH" ]
}

@test "the help scripts print something" {
  for script in help.overview help.deps help.links; do
    plugin "$script"
    succeeds
    [ -n "$output" ]
  done
}
