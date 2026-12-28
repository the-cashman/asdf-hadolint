# Loaded by the .bats files. The stubs in tests/stubs replace uname, git and curl, so nothing here
# uses the network and every platform can be tested on every machine.
#
# Don't use [[ ]] or ! in a test: in bash 3.2 a test goes on when they fail. Use the functions below.

bats_require_minimum_version 1.5.0

setup() {
  PLUGIN_DIR="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  PATH="$PLUGIN_DIR/tests/stubs:$PATH"

  export FAKE_OS=Linux FAKE_ARCH=x86_64
  export FAKE_TAGS="$PLUGIN_DIR/tests/fixtures/tags.txt" FAKE_LATEST=2.18.0
  export FAKE_RELEASES="$BATS_TEST_TMPDIR/releases" CURL_LOG="$BATS_TEST_TMPDIR/curl.log"
  touch "$CURL_LOG"

  export ASDF_INSTALL_TYPE=version
  # With a space, because home directories can have one.
  export ASDF_DOWNLOAD_PATH="$BATS_TEST_TMPDIR/my downloads"
  export ASDF_INSTALL_PATH="$BATS_TEST_TMPDIR/my installs"
}

# plugin <script> [argument...]: runs a script from bin/ with /bin/bash, which is 3.2 on macOS.
# Sets status, output (stdout) and stderr.
plugin() {
  local script="$1"
  shift
  run --separate-stderr /bin/bash "$PLUGIN_DIR/bin/$script" "$@"
}

# publish <version> <asset> [content]: adds a file to the fake releases.
publish() {
  mkdir -p "$FAKE_RELEASES/v$1"
  printf '%s\n' "${3:-hadolint $1}" > "$FAKE_RELEASES/v$1/$2"
}

# sha256_of <version> <asset>: the checksum of a published file.
sha256_of() {
  if command -v sha256sum > /dev/null; then
    sha256sum "$FAKE_RELEASES/v$1/$2" | cut -d ' ' -f 1
  else
    shasum -a 256 "$FAKE_RELEASES/v$1/$2" | cut -d ' ' -f 1
  fi
}

show_result() {
  printf 'status: %s\nstdout: %s\nstderr: %s\n' "$status" "$output" "${stderr:-}"
  return 1
}

succeeds() {
  [ "$status" -eq 0 ] || show_result
}

# fails_with <text>: the script failed and explained it on stderr.
fails_with() {
  [ "$status" -ne 0 ] || show_result
  warns "$1"
}

# warns <text>: the script printed this on stderr.
warns() {
  case "$stderr" in
    *"$1"*) ;;
    *) show_result ;;
  esac
}

prints() {
  [ "$output" = "$1" ] || show_result
}

mentions() {
  case "$output" in
    *"$1"*) ;;
    *) show_result ;;
  esac
}

is_empty_dir() {
  [ -z "$(ls -A "$1")" ] || {
    ls -lA "$1"
    return 1
  }
}
