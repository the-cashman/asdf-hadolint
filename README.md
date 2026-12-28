# asdf-hadolint

[![Test](https://github.com/the-cashman/asdf-hadolint/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/the-cashman/asdf-hadolint/actions/workflows/test.yml)
[![Lint](https://github.com/the-cashman/asdf-hadolint/actions/workflows/lint.yml/badge.svg?branch=main)](https://github.com/the-cashman/asdf-hadolint/actions/workflows/lint.yml)

[hadolint](https://github.com/hadolint/hadolint) plugin for the [asdf version manager](https://asdf-vm.com).
It installs the executables that hadolint's project publishes on GitHub, for macOS and Linux.

## Install

Add the plugin:

```shell
asdf plugin add hadolint https://github.com/the-cashman/asdf-hadolint.git
```

Install hadolint and use it:

```shell
asdf install hadolint latest
asdf set --home hadolint latest # with asdf 0.15 or older: asdf global hadolint latest
hadolint --version
```

`asdf list all hadolint` shows the available versions. `latest:2` is the newest 2.x, and `latest:2.1` the
newest 2.1.x, not 2.18.0. To update the plugin itself, run `asdf plugin update hadolint`.

The plugin needs `bash`, `curl`, `git`, and `sha256sum` or `shasum`. macOS has all of them after
`xcode-select --install`.

## Supported versions

| hadolint         | macOS, Apple Silicon              | macOS, Intel           | Linux, x86_64   | Linux, arm64 |
| ---------------- | --------------------------------- | ---------------------- | --------------- | ------------ |
| 2.13.1 and newer | yes                               | yes, except 2.15.0     | yes             | yes          |
| 2.12.1-beta      | with Rosetta 2                    | yes                    | yes             | yes          |
| 2.10.0 to 2.12.0 | no                                | no                     | yes             | yes          |
| 1.2.3 to 2.9.3   | 1.14.0 and 1.15.0, with Rosetta 2 | only 1.14.0 and 1.15.0 | yes             | no           |
| 1.1 to 1.2.2     | with Rosetta 2                    | yes                    | yes, with glibc | no           |

On Linux arm64, `asdf list all` and `latest` only offer the versions with a build for it. On a Mac they
offer all versions, also the ones that don't run there.

The plugin tries each executable. If it doesn't run on your machine, the plugin prints a warning and
installs it anyway, so that `asdf install` still works for a `.tool-versions` file that you share with
other machines. To run hadolint on a Mac, use 2.13.1 or newer.

The gaps are in what upstream published:

- macOS stops most of the builds from 1.2.3 to 2.12.0 as soon as they start, because they are packed
  with UPX. This was tested on macOS 15, 26 and 27.
- The Intel build of 2.15.0 is really the one for Apple Silicon.
- Since 2.15.0, upstream's macOS builds are made for macOS 15 or newer. In 2.13.1 and 2.14.0 it was
  macOS 14 for Apple Silicon and macOS 13 for Intel. macOS 14 and older weren't tested.

## Verification

All downloads use HTTPS and come from hadolint's releases on GitHub. The plugin compares them with the
SHA-256 checksums that upstream publishes for 2.11.0 and newer, and stops when they differ. Older
versions have no checksums, and the plugin says so when it installs one. A file that isn't an
executable, or isn't hadolint, is never installed.

A checksum from the same release protects against a damaged download, not against a compromised
release.

## Troubleshooting

- **`hadolint: command not found` or `No version is set`**: choose a version with `asdf set`, and check
  that asdf's shims are on your `PATH`, as described in
  [asdf's guide](https://asdf-vm.com/guide/getting-started.html).
- **A 404 for a new version**: update the plugin with `asdf plugin update hadolint`.
- **A new version isn't listed yet**: upstream creates the tag first and publishes the files later, so far
  within two hours. The plugin lists the version when the files are there.
- **A pre-release isn't listed**: the plugin leaves out pre-releases that are newer than the latest
  release. You can still install one by its number.
- **`Assertion ... failed` with 1.2.3 to 1.7.0 on Linux**: these builds crash with some locales of
  current distributions. Use a newer version, or set `LC_ALL=C`, which helps except with 1.2.3 and 1.2.4
  on Debian and Ubuntu.

The plugin doesn't use GitHub's API, so it has no rate limit and needs no token.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for the tests and for what to do when upstream changes its
releases. Thanks to
[everyone who contributed](https://github.com/the-cashman/asdf-hadolint/graphs/contributors).

## License

[GPL-3.0](LICENSE)
