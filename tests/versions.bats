#!/usr/bin/env bats
# bin/list-all and bin/latest-stable

load helper

has_version() {
  case " $output " in
    *" $1 "*) ;;
    *) return 1 ;;
  esac
}

@test "list-all prints all versions on one line, oldest first" {
  plugin list-all
  succeeds
  [ "${#lines[@]}" -eq 1 ]
  [ "$(wc -w <<< "$output")" -eq 85 ]
  [ "${output%% *}" = "1.1" ]
  [ "${output##* }" = "2.18.0" ]
  mentions " 1.2.2 1.2.3-rc1 1.2.3 1.2.4 "
  mentions " 1.9.0 1.10.0 "
  mentions " 2.9.3 2.10.0 2.11.0 2.12.0 2.12.1-beta 2.13.1 "
}

@test "list-all leaves out tags that have no release" {
  plugin list-all
  succeeds
  for version in 1.0 1.7.3 1.17.0 2.8.1-armtest 2.13.0-beta 2.13.1-beta 2.16.0; do
    if has_version "$version"; then
      echo "lists $version"
      return 1
    fi
  done
}

@test "list-all leaves out a new tag until its release is published" {
  FAKE_LATEST=2.17.0 plugin list-all
  succeeds
  [ "${output##* }" = "2.17.0" ]
}

@test "list-all lists every tag when the latest release is unknown" {
  FAKE_LATEST="" plugin list-all
  succeeds
  [ "${output##* }" = "2.18.0" ]
}

@test "list-all ignores tags that aren't versions" {
  FAKE_TAGS="$BATS_TEST_TMPDIR/tags"
  printf '%s\t%s\n' a refs/tags/v2.18.0 b refs/tags/nightly c refs/tags/v2 d refs/tags/v2.17.0 > "$FAKE_TAGS"
  plugin list-all
  succeeds
  prints "2.17.0 2.18.0"
}

@test "list-all and latest-stable fail when the tags can't be read" {
  FAKE_TAGS="$BATS_TEST_TMPDIR/missing"
  plugin list-all
  fails_with "Could not list the versions"
  prints ""
  plugin latest-stable
  fails_with "Could not list the versions"
  prints ""
}

@test "Linux arm64 only gets the versions with a build for it" {
  export FAKE_ARCH=aarch64
  plugin list-all
  succeeds
  prints "2.10.0 2.11.0 2.12.0 2.12.1-beta 2.13.1 2.14.0 2.15.0 2.15.1 2.16.1 2.17.0 2.18.0"
  plugin latest-stable 2.9
  fails_with "No stable version matches '2.9'"
}

@test "Macs get all versions" {
  export FAKE_OS=Darwin FAKE_ARCH=arm64
  plugin list-all
  succeeds
  [ "$(wc -w <<< "$output")" -eq 85 ]
}

@test "list-all works in a directory with a broken .git file" {
  cd "$BATS_TEST_TMPDIR"
  echo "gitdir: /missing" > .git
  plugin list-all
  succeeds
}

@test "the plugin's scripts have no here-documents" {
  # bash before 5.1 needs a temporary file for them, which fails in a read-only container.
  run grep -n '^[^#]*<<' "$PLUGIN_DIR"/bin/* "$PLUGIN_DIR/lib/utils.bash"
  [ "$status" -eq 1 ]
}

@test "list-all ignores GREP_OPTIONS" {
  # Only Apple's grep still reads it.
  GREP_OPTIONS="--color=always" plugin list-all
  succeeds
  [ "${output%% *}" = "1.1" ]
}

@test "latest-stable prints the newest version" {
  plugin latest-stable
  succeeds
  prints "2.18.0"
  plugin latest-stable ""
  prints "2.18.0"
}

@test "latest-stable accepts the query that asdf 0.15 sends by default" {
  plugin latest-stable "[0-9]"
  succeeds
  prints "2.18.0"
}

@test "latest-stable matches whole parts of the version" {
  while read -r query expected; do
    plugin latest-stable "$query"
    succeeds
    prints "$expected"
  done << 'EOF'
1       1.23.0
1.2     1.2.6
2       2.18.0
2.      2.18.0
v2      2.18.0
2.1     2.1.0
2.9     2.9.3
2.15.0  2.15.0
EOF
}

@test "latest-stable fails when nothing matches" {
  # The last one would match if the query were used as a pattern.
  for query in 3 2.16.0 2.18.00 "2?1"; do
    plugin latest-stable "$query"
    fails_with "No stable version matches '$query'"
    prints ""
  done
}

@test "latest-stable never prints a pre-release" {
  plugin latest-stable 2.12
  prints "2.12.0"
  plugin latest-stable 2.12.1
  fails_with "No stable version matches '2.12.1'"
  prints ""
}

@test "latest-stable doesn't print a version that isn't published yet" {
  FAKE_LATEST=2.17.0 plugin latest-stable
  succeeds
  prints "2.17.0"
}
