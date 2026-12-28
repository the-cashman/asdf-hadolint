# Contributing

## Set up

The tools for the tests and checks are in [.tool-versions](.tool-versions):

```shell
for tool in actionlint bats shellcheck shfmt; do asdf plugin add "$tool"; done
asdf install
```

## Test

```shell
scripts/format.bash                 # format the scripts
scripts/lint.bash                   # ShellCheck, shfmt and actionlint
bats tests                          # unit tests, without network
tests/integration.bash 2.12.0 latest  # install these versions with your asdf
scripts/check-upstream.bash         # compare the file names with upstream's releases
```

`tests/integration.bash` installs the plugin from your last commit into a temporary directory, so
commit first. It doesn't touch your own asdf installation.

GitHub Actions runs all of this for every pull request, on macOS (Apple Silicon and Intel) and Linux
(x86_64 and arm64).

If you use [pre-commit](https://pre-commit.com), `pre-commit install` runs the lint script and a few
other checks before each commit. This is optional.

## Rules for the scripts in bin/ and lib/

- They have to run with the bash 3.2 and the BSD tools of macOS. That rules out associative arrays,
  `mapfile`, `${name,,}`, `sort -V`, `grep -P` and `readlink -f`, among others.
- They need nothing except bash, curl, git and standard tools. In particular no jq, and no GitHub
  API, because its rate limit for anonymous requests is low.
- They don't call asdf.

## When upstream changes its releases

The tests also run every day. When the job "Compare with upstream's releases" fails, look at its
output and change `lib/utils.bash`:

- A file was renamed: `asset_name`, or `checksum_name` for the checksums.
- A version has a tag but no files: `UNAVAILABLE_VERSIONS`.
- "has downloads, but isn't listed": upstream has probably marked an older release, such as a backport, as
  the latest one. `list_all_versions` leaves out everything newer than that. Ask upstream to mark the
  right release. Until then, the newer versions can still be installed by their number.

Add a unit test in `tests/download.bats`, and the versions on both sides of the change to
`.github/workflows/test.yml`.

GitHub turns the daily run off after 60 days without activity in the repository. Turn it on again
under Actions > Scheduled.

## Releases

The commit messages on `main` follow [Conventional Commits](https://www.conventionalcommits.org).
From them, release-please keeps a pull request with the next version and the changelog. Merging that
pull request makes the release. asdf itself always installs the plugin from `main`.
