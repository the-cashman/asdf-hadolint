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

@test "latest-stable filters by the start of the version" {
  plugin latest-stable 1
  prints "1.23.0"
  plugin latest-stable 2.9
  prints "2.9.3"
  plugin latest-stable 2.15.0
  prints "2.15.0"
}

@test "latest-stable never prints a pre-release" {
  plugin latest-stable 2.12
  prints "2.12.0"
  plugin latest-stable 2.12.1
  fails_with "No stable version starts with '2.12.1'"
  prints ""
}

@test "latest-stable doesn't print a version that isn't published yet" {
  FAKE_LATEST=2.17.0 plugin latest-stable
  succeeds
  prints "2.17.0"
}
