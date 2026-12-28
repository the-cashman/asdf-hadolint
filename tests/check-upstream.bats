#!/usr/bin/env bats
# scripts/check-upstream.bash

load helper

# release <version>: publishes everything that the plugin expects of 2.15.1 and newer.
release() {
  for file in hadolint-macos-arm64 hadolint-macos-x86_64 hadolint-linux-arm64 \
    hadolint-linux-x86_64 checksums.sha256; do
    publish "$1" "$file"
  done
}

# check <version>...: runs the script while upstream has these tags.
check() {
  FAKE_TAGS="$BATS_TEST_TMPDIR/tags"
  printf 'x\trefs/tags/v%s\n' "$@" > "$FAKE_TAGS"
  GITHUB_API_TOKEN="" run --separate-stderr /bin/bash "$PLUGIN_DIR/scripts/check-upstream.bash"
}

@test "nothing to report when everything is there" {
  release 2.17.0
  release 2.18.0
  check 2.17.0 2.18.0
  succeeds
  prints "Checked 8 files of 2 versions: 0 problems"
}

@test "a pre-release newer than the latest release is fine" {
  release 2.18.0
  release 2.19.0-beta
  check 2.18.0 2.19.0-beta
  succeeds
  prints "Checked 4 files of 1 versions: 0 problems"
}

@test "it fails when the latest release is unknown" {
  release 2.18.0
  FAKE_LATEST="" check 2.18.0
  [ "$status" -eq 1 ]
  mentions "releases/latest doesn't lead to a version"
}

@test "missing files are reported" {
  release 2.17.0
  release 2.18.0
  rm "$FAKE_RELEASES/v2.17.0/hadolint-macos-arm64" "$FAKE_RELEASES/v2.18.0/checksums.sha256"
  check 2.17.0 2.18.0
  [ "$status" -eq 1 ]
  mentions "PROBLEM: 2.17.0 has no hadolint-macos-arm64"
  mentions "PROBLEM: 2.18.0 has no checksums.sha256"
}

@test "a release that list-all hides is reported" {
  release 2.17.0
  release 2.18.0
  FAKE_LATEST=2.17.0 check 2.17.0 2.18.0
  [ "$status" -eq 1 ]
  mentions "PROBLEM: v2.18.0 has downloads, but isn't listed"
}
