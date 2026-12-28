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

@test "install refuses an executable that doesn't run" {
  downloaded 'echo "wrong CPU" >&2; exit 126'
  ASDF_INSTALL_VERSION=2.18.0 plugin install
  fails_with "doesn't run on this machine (exit status 126)"
  fails_with "wrong CPU"
  [ ! -e "$ASDF_INSTALL_PATH" ]
  is_empty_dir "$ASDF_DOWNLOAD_PATH"
}

@test "install refuses a file that only looks like an executable" {
  # bash runs both as a script that succeeds.
  for content in "" "exit 0"; do
    downloaded ""
    printf '%s' "$content" > "$ASDF_DOWNLOAD_PATH/hadolint"
    ASDF_INSTALL_VERSION=2.10.0 plugin install
    fails_with "The downloaded file isn't hadolint"
    [ ! -e "$ASDF_INSTALL_PATH" ]
  done
}

@test "install only warns about the builds that macOS is known to stop" {
  export FAKE_OS=Darwin FAKE_ARCH=arm64
  for version in 1.2.3 2.12.0; do
    rm -rf "$ASDF_INSTALL_PATH"
    downloaded 'kill -SEGV $$'
    ASDF_INSTALL_VERSION="$version" plugin install
    succeeds
    warns "WARNING: hadolint $version will not run on this Mac"
    [ -x "$ASDF_INSTALL_PATH/bin/hadolint" ]
  done
}

# refuses <system> <version> <shell command> <its exit status>
refuses() {
  downloaded "$3"
  FAKE_OS="$1" ASDF_INSTALL_VERSION="$2" plugin install
  fails_with "doesn't run on this machine (exit status $4)"
  [ ! -e "$ASDF_INSTALL_PATH" ]
}

@test "install fails when anything else doesn't run" {
  refuses Darwin 1.2.2 'kill -KILL $$' 137
  refuses Darwin 2.12.1-beta 'kill -KILL $$' 137
  refuses Darwin 2.18.0 'kill -KILL $$' 137
  refuses Darwin 2.12.0 'exit 126' 126
  refuses Linux 2.12.0 'kill -KILL $$' 137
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

@test "install removes only its own file when it fails" {
  downloaded 'echo "Usage: hadolint"'
  mkdir -p "$ASDF_INSTALL_PATH/bin" "$BATS_TEST_TMPDIR/path"
  touch "$ASDF_INSTALL_PATH/bin/other"
  # A cp that stops half way.
  cat > "$BATS_TEST_TMPDIR/path/cp" << 'EOF'
#!/bin/sh
echo half > "$2"
exit 1
EOF
  chmod +x "$BATS_TEST_TMPDIR/path/cp"
  PATH="$BATS_TEST_TMPDIR/path:$PATH" ASDF_INSTALL_VERSION=2.18.0 plugin install
  fails_with "Could not install hadolint 2.18.0"
  [ "$(ls -A "$ASDF_INSTALL_PATH/bin")" = "other" ]
}

@test "install refuses empty paths" {
  downloaded 'echo "Usage: hadolint"'
  ASDF_INSTALL_PATH="" ASDF_INSTALL_VERSION=2.18.0 plugin install
  fails_with "ASDF_DOWNLOAD_PATH or ASDF_INSTALL_PATH is empty"
  ASDF_DOWNLOAD_PATH="" ASDF_INSTALL_VERSION=2.18.0 plugin install
  fails_with "ASDF_DOWNLOAD_PATH or ASDF_INSTALL_PATH is empty"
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
