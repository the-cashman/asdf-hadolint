#!/usr/bin/env bats

setup() {
  source ./lib/utils.bash
}

@test "semver_compare" {
  result="$(semver_compare "2.13.1" "2.13.1"; echo $?)"
  [ "$result" -eq 0 ]

  result="$(semver_compare "2.13.0" "2.13.1"; echo $?)"
  [ "$result" -eq 1 ]

  result="$(semver_compare "2.13.2" "2.13.1"; echo $?)"
  [ "$result" -eq 0 ]

  result="$(semver_compare "2.12.1" "2.13.1"; echo $?)"
  [ "$result" -eq 1 ]

  result="$(semver_compare "2.14.1" "2.13.1"; echo $?)"
  [ "$result" -eq 0 ]

  result="$(semver_compare "1.13.1" "2.13.1"; echo $?)"
  [ "$result" -eq 1 ]

  result="$(semver_compare "3.13.1" "2.13.1"; echo $?)"
  [ "$result" -eq 0 ]
}
