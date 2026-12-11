---
title: Development Tools
has_children: true
has_toc: true
nav_order: 3
---

The scripts in `tools/` run the same checks as the `analyze-test` GitHub Actions workflow,
so a local run and a CI run agree on what passes.

Run them from the root of an extension repository, after sourcing its `.devenv`:

```bash
source .devenv
verify.sh
```

A repository's `.devenv` bootstraps `$WEEWX_TOOL_PATH` and sources the shared
`tools/devenv.sh`, which puts that directory on `PATH`, selects the development
default Python from `supported-pythons`, and sets the other shared settings.

The environment check and the test suites can be run on more than one interpreter, one `--python`
per pyenv version, so the oldest and the newest the project supports are covered in a single pass:

```bash
verify.sh --python 3.9.13 --python 3.15.2
```

Only the steps whose result depends on the interpreter are repeated. `lint.sh` and the other
static checks run once, on the newest supported version, as the workflow lints a single matrix
cell. The versions must already be installed in pyenv; a prefix such as `3.9` resolves to the
installed version.

The supported versions live in `tools/supported-pythons`, one per line, oldest first: the first is
the development default and the last is the latest. `tools/versions.sh` reads them, and the tools
read them from there; `verify.sh` runs its `--check`, which reports a workflow, the
`.devenv-template`, or a consumer's `.devenv` that disagrees with it, and a `.devenv` that pins a
version rather than sourcing the shared `devenv.sh`. The development default is the oldest, so a
newer language feature fails locally rather than in the oldest CI cell.

## Provisioning a development machine

`setup.sh` builds the tree the tools expect: the checkouts under `$WEEWX_CODE_ROOT` (default
`$HOME/weewx_code`) and the station under `$WEEWX_DATA_DIR` (default `$HOME/weewx-data`). Which
repositories and WeeWX releases it clones is the `EDIT THESE` block at its top — edit that block
for a different machine. It needs `git`, `curl`, and `$PYTHON` (default `python3`) on `PATH`, and
reports each action as a create, skip, or error:

- clones the workspace, extension, fork, and contrib repositories, checking out the branches named
  in its `BRANCHES` list;
- downloads and unpacks the WeeWX releases in `WEEWX_VERSIONS`, and clones the upstream and fork
  WeeWX checkouts;
- links the aliases the tools look up: `weewx-mqtt/weewx-fork`, the `weewx` links in the mqtt,
  extensions, and contrib trees, and the `weewx` link beside the code root;
- creates the station in `weewx-data` with the fork's `weectl.py station create` when no
  `weewx.conf` exists yet, makes its `run/` directory, and links the extension modules and skins
  into `bin/user` and `skins`.

A second run leaves the tree as it is (`0 created, 100 skipped`) and never deletes or recreates an
existing station, so fixing one reported error and re-running resumes where the broken run stopped.
`--dry-run` reports what would happen and changes nothing.

Because the stock configuration uses WeeWX's simulator driver, a base `weewxd` can be run against
the new station as-is — no hardware or assembled configuration needed. Assembling the development
configuration (step 1 below) replaces that stock configuration.

`setup.sh` deliberately does not own the rest of provisioning. In order:

1. **Assemble `weewx.conf`** from the fragments in the `configs` repository:
   `$WEEWX_CODE_ROOT/configs/extensions/build-dev-mqttreplicate-config.sh` runs `buildConfig.py` over them,
   replacing the station's stock configuration (the replaced file is kept as `.bkup`). For the
   simulator driver instead of mqttreplicate, run `build-dev-simulator-config.sh` in the same
   directory instead.
2. **Install the supported Pythons and their pip dependencies.**
   `install-supported-pythons.sh` installs every version in `tools/supported-pythons` (the first
   is the development default) with the pip dependencies the tools and extensions need —
   `configobj`, `ct3`, `Pillow`, `paho-mqtt`, `jplephem`, `skyfield`, and `boto3`/`six` for the
   AWS-S3 report's upload generator. A version pyenv already has gets only its pip dependencies
   refreshed, unless `--force-install` rebuilds it; on macOS the build goes through
   `build-pythons.sh`'s Homebrew-sqlite fix, and on Linux it needs the system packages listed
   under [Platforms](#platforms) below. `install-python.sh <version>` does the same for one
   version.
3. **(Optional) Report checkout versions** — which branch and release each checkout is on, to
   choose what to check against:
   `$WEEWX_CODE_ROOT/weewx-extensions/development-tools/tools/listVersions.py`.
4. **Start the daemon** with whatever supervises the station; `setup.sh` does not start `weewxd`.

```bash
setup.sh --dry-run   # preview; changes nothing
setup.sh             # run from $HOME
"$WEEWX_CODE_ROOT/configs/extensions/build-dev-mqttreplicate-config.sh"
install-supported-pythons.sh
```

A copy of the script can also be fetched straight from the repository with wget instead of
cloning it:

```bash
wget -O setup.sh https://raw.githubusercontent.com/weewx-extensions/development-tools/master/tools/setup.sh
```

## Platforms

The scripts run on Linux, which is what CI uses, and on macOS. They are written for bash 3.2, the
`/bin/bash` macOS ships, and for the utilities both systems provide, so they need neither Homebrew's
bash nor coreutils.

Building a Python with pyenv on Linux needs a compiler and the development libraries CPython links
against; Pillow and numpy built from source (only when no wheel fits the interpreter) additionally
need their system libraries. Install them once per machine — the scripts never invoke `sudo` or a
package manager:

```bash
sudo apt-get update
sudo apt-get install -y build-essential libssl-dev zlib1g-dev libbz2-dev \
    libreadline-dev libsqlite3-dev libffi-dev liblzma-dev libjpeg-dev \
    gfortran libblas-dev liblapack-dev pkg-config ninja-build
```

Pip prefers the binary wheels for Pillow and numpy, so `libjpeg-dev`, the Fortran/BLAS packages and
`ninja-build` are only exercised for an interpreter or platform with no wheel yet; a numpy source
build also needs GCC >= 10.3 (install the newest `gcc-N` the release offers, and point
`CC`/`CXX`/`FC` at it if the default `gcc` is older). `install-python.sh` points at the relevant
command above when a source build fails for those headers or libraries.

On 32-bit ARM (`armv7l`/`armv6l`, e.g. older Raspberry Pi OS) there are no modern numpy wheels, so
pip always builds from source: `install-python.sh` pins `numpy==1.26.4` there for Python ≤ 3.12
(the last pre-meson release, which builds with GCC 10.2 and no ninja). Python ≥ 3.13 needs
numpy ≥ 2 and therefore GCC ≥ 10.3 with `ninja-build` — in practice a newer OS release (e.g.
Raspbian 12, GCC 12) on such a machine; where no suitable GCC exists, the installer skips
`jplephem` and `skyfield` (and thus numpy) for those versions with a warning, so extensions needing
jplephem/skyfield will not run there until the OS is upgraded. Source builds also parallelise
aggressively and can be OOM-killed on low-memory boards; add swap or limit ninja jobs if
`cython`/`cc1` shows as `Killed`.

The mosquitto broker is the one macOS difference: Homebrew installs it into `/opt/homebrew/sbin`,
which it keeps off `PATH`, and the integration tests skip themselves without the binary. Add it:

```bash
export PATH="/opt/homebrew/sbin:$PATH"
```

`checkenv.sh` reports that binary as missing, so a skipped suite does not pass unnoticed.

The e2e suite uses the default port, so it needs a broker at `localhost:1883`;
`brew services start mosquitto` on macOS. `checkenv.sh` reports that one too, when the e2e suite is
configured.

`tagversions.sh` takes its version order from `git` and maps the releases with `awk`, and
`watch*.sh` poll with `find`, so neither needs GNU `sort` or `inotifywait`.

## Scripts

Grouped by what they are for: the local mirror of the CI run, the files and versions that must agree
across repositories, the provisioning of a development machine, and the upkeep of the repositories
themselves.

### Verify and test

These run the same steps as the `analyze-test` workflow, and `verify.sh` runs all of them.

| Script | Does | Corresponding CI step |
| --- | --- | --- |
| `verify.sh` | Runs `checkenv.sh`, `lint.sh`, `actionlint.sh`, `refs.sh`, `versions.sh`, `configs.sh`, `commonrepos.sh`, and `alltests.sh`; with `--python`, repeats the environment check and the tests on each version. | - |
| `checkenv.sh` | Verifies weewx, paho, the tools, and the brokers the integration and e2e suites need. Reports every miss at once, and notes an interpreter outside the supported versions. | Install dependencies |
| `lint.sh` | Runs pylint and flake8 over `WEEWX_LINT_PATHS` on the newest supported version, failing if either reports unless `WEEWX_LINT_FAIL` is `0`. | Lint with pylint / flake8 |
| `actionlint.sh` | Lints `.github/workflows`, downloading the pinned actionlint into `tools/` on first use. | Lint the workflows |
| `alltests.sh` | Runs the suites in `WEEWX_TEST_SUITES`, skipping suites with no directory, and stops at the first failure. | All of the test steps |
| `unittests.sh` | Runs `bin/user/tests/unit`. | Unit tests |
| `functests.sh` | Runs `bin/user/tests/func`. | Function tests |
| `integtests.sh` | Runs `bin/user/tests/integ` with `--import-mode=append`. | Integration tests |
| `e2etests.sh` | Runs `bin/user/tests/e2e`. | E2E tests |
| `coverage.sh` | Measures unit test coverage, writes the HTML and XML reports. | Code Coverage |
| `cov-func.sh` | Measures function test coverage, writes the HTML and XML reports. | - |
| `watch*.sh` | Re-runs a suite, and the coverage report, when its script, the module, or the tests change. | - |

`actionlint.sh` treats `tools/actionlint` as a cache, not a vendored file: it is in `.gitignore`,
the cached binary is used only when it matches the pinned release, an actionlint on `PATH` stands in
when nothing is cached, and otherwise the release is downloaded. Offline, the step reports and
passes rather than blocking `verify.sh`.

### Shared files, versions, and refs

What has to be the same in every repository: the configs, the vendored common modules, the
supported interpreters, and the reusable workflow refs.

| Script | Does | Corresponding CI step |
| --- | --- | --- |
| `configs.sh` | Copies the shared config files from `development-tools/config`; with `--check`, fails when a copy has drifted. | - |
| `commonrepos.sh` | Copies the files of the shared repositories; `--check` reports drift. | Check the common repositories |
| `versions.sh` | Reads the supported Python versions from `supported-pythons`; `--check` reports a workflow, the `.devenv-template`, or a consumer's `.devenv` that disagrees with it, and a `.devenv` that pins a version. | - |
| `refs.sh` | Points the reusable workflow refs at the current major version tag, or with `--check`, reports the stale ones; `-C DIR` selects another checkout. | - |

`configs.sh --check` skips a config the repository does not carry, as the workflow's check does, so
`verify.sh` passes in a repository that keeps only some of them. `development-tools` itself is one:
it keeps `.flake8` at its root and the rest under `config/`.

### Set up a development machine

`devenv.sh` is sourced by every `.devenv` and supplies the shared settings; the others build,
install, or diagnose what is on the machine. The steps with no script yet stay manual, under
*Provisioning a development machine*, above.

| Script | Does | Corresponding CI step |
| --- | --- | --- |
| `devenv.sh` | The shared settings every repository sources from its `.devenv`; selects the development default Python and the `WEEWX_*` defaults. | - |
| `setup.sh` | Builds the development tree under `$HOME`: clones the repositories in its `EDIT THESE` block, unpacks the WeeWX releases, creates the station in `weewx-data` when absent, and links the extension modules and skins into it. Reports each create, skip, or error. | - |
| `buildConfig.py` | Assembles the station's `weewx.conf` from the base file and the fragments in the `configs` repository, merging their sections, engine services, and comments; `--server`, `--secrets`, and `--overrides` layer on per-machine files, and the file it replaces is kept as `.bkup`. `configs/extensions/build-dev-mqttreplicate-config.sh` is the worked invocation. | - |
| `install-python.sh` | Installs a pyenv version and the pip dependencies the tools and extensions need into it; the dependencies belong to an interpreter, so this is per version. With `--no-global`, it leaves the pyenv global version alone; with `--no-build`, it only installs the pip dependencies into an already-installed version. Run from `$HOME`. | - |
| `install-supported-pythons.sh` | Installs the versions in `supported-pythons` (or the named versions) by wrapping `install-python.sh --no-global`, which also installs the pip dependencies into each; it leaves the pyenv global version alone; versions pyenv already has get only a pip refresh unless `--force-install` is given. | - |
| `build-pythons.sh` | Rebuilds pyenv interpreters against Homebrew's SQLite (and the OpenSSL each one uses); `--verify-only` checks them. macOS only. | - |
| `sqlite-fork-repro.py` | Reproduces the fork-after-SQLite SIGSEGV, to check whether an interpreter is affected. macOS only. | - |

### Repository and release upkeep

Creating repositories, keeping checkouts current, and maintaining the floating version tags.

| Script | Does | Corresponding CI step |
| --- | --- | --- |
| `new-repo.sh` | Creates a new repository: `git init` of `DIR/NAME` on the workspaces' branch, `master` (override with `-b`), and copies the templated files into it — `.devenv`, `.env`, `CHANGELOG.md`, `docs/`, `.github/workflows/`, `sonar-project.properties` — where values are not yet known they read `REPLACE_ME` and the new repository's name fills the values that are its own. Run it from the workspace you want — `weewx-mqtt` or `weewx-extensions` both qualify. | - |
| `update-repo.sh` | Pulls one checkout and updates its tags; `-C DIR` selects another checkout. | - |
| `each-repo.sh` | Runs a command in every git checkout under a directory, with the checkout as the working directory; `--directory DIR` selects the directory, and `--latest` limits it to the checkouts that carry the floating `latest` tag. | - |
| `listVersions.py` | Fetches every checkout named in the script, under `$HOME/weewx_code` plus `$HOME/weewx`, and prints each one's branch and last commit, so a workspace can be compared at a glance; a missing checkout is reported and a stalled `git` is killed rather than hanging. | - |
| `tagversions.sh` | Creates or repairs the floating `vX`, `vX.Y`, and `latest` tags from the release tags; `--check` reports drift, and `-C DIR` selects another checkout. | - |
| `runworkflow.sh` | Dispatches a workflow on GitHub and watches it. | - |

`each-repo.sh` is the workspace runner: it runs any command in every checkout under a directory,
with that checkout as the working directory. `each-repo.sh update-repo.sh` is the batch form of
`update-repo.sh`, and `each-repo.sh tagversions.sh --check` or `each-repo.sh refs.sh --check` sweeps
a workspace without a `for` loop. `each-repo.sh --latest git status` limits the sweep to the
repositories that carry the floating `latest` tag, skipping the WeeWX release checkouts and the
sample repository.

## Homebrew interpreters

`build-pythons.sh` and `sqlite-fork-repro.py` are the pair for one macOS problem: on
macOS 27.2.1 (Apple's libsqlite3 3.54.0) opening *any* SQLite database in a forked child died
with a SIGSEGV inside `libsqlite3.dylib`, taking the forked worker with it. Against Homebrew's
sqlite 3.54.1 the same fork survives. Every interpreter tested was affected (3.9.13, 3.10.22,
3.14.10, 3.15.2, and the system 3.9.6) and whether a process crashed at all was decided per
process, so it presented as an intermittent hang rather than a crash.

```bash
build-pythons.sh                 # rebuild and verify the oldest and newest supported versions
build-pythons.sh 3.14.10         # a version it does not know, with pyenv's OpenSSL choice
build-pythons.sh --verify-only   # report what is installed, change nothing
```

It rebuilds the interpreter, so the OpenSSL each version is built against is listed in the script,
and a bare run covers the ends of `tools/supported-pythons`. `build-pythons.sh --verify-only`
checks the extension's recorded library, the version loaded at runtime, and the OpenSSL, because
only the last two prove that the swap took effect. A plain `pyenv install -f` undoes the fix:
CPython's configure reaches `sqlite3` through Homebrew's shim for the macOS SDK, so the script
fails in preflight rather than building that.

```bash
python3 sqlite-fork-repro.py --trials 3                          # in-memory databases
python3 sqlite-fork-repro.py --database ~/weewx-data/archive.sdb # a real one
```

It forks children that each open a database, exits `0` when all survived, `1` when any was
killed, and `2` on a hang, so it can be run in a loop to compare interpreters or to confirm a
rebuild. Both scripts are macOS only, and they live here so the diagnosis stays with the fix.

## Settings

The scripts read these from the environment, normally set in `.devenv`.
`tools/common.sh` supplies the defaults and is sourced by every script.

| Setting | Default | Purpose |
| --- | --- | --- |
| `WEEWX_MODULE_NAME` | - | The module under test, e.g. `mqttsubscribe`. |
| `WEEWX_TOOL_PATH` | - | This `tools` directory, added to `PATH`. |
| `WEEWX_PYENV_VERSION` | `supported-pythons`, first entry | The development default, selected by the shared `devenv.sh`; exported as `PYENV_VERSION`. |
| `WEEWX_PYTHONPATH` | `bin` | `PYTHONPATH` for the tests. With weewx installed, `bin` is enough. |
| `WEEWX_LINT_PATHS` | `bin/user/${WEEWX_MODULE_NAME}.py` | What `lint.sh` checks, the workflow's `lint-paths` input. |
| `WEEWX_LINT_FAIL` | `1` | With `0`, `lint.sh` reports the findings without failing, the workflow's `lint-fail` input. |
| `WEEWX_COMMON_REPOS` | - | The shared repositories this repository vendors, the workflow's `common-repos` input. |
| `WEEWX_COMMON_SRC` | `..` | The directories searched for the shared checkouts; colon-separated, first match wins. |
| `WEEWX_TEST_SUITES` | `unit func integ e2e` | What `alltests.sh` runs. |
| `WEEWX_HTML` | `0` | With `1`, writes the HTML test reports. Needs `pytest-html`. |
| `WEEWX_RESULTS_DIR` | `results` | Where the reports are written. |

The shared `tools/devenv.sh` sets the interpreter and `WEEWX_PYTHONPATH` from there; a repository
overrides either in its own `.devenv` when it needs to. `WEEWX_PYENV_VERSION` is exported as
`PYENV_VERSION`, so the `python` and `pytest` of the development shell follow it.

The workflow installs weewx from PyPI, so `WEEWX_PYTHONPATH` only needs the checkout. Until weewx is
installed, the shared `devenv.sh` points it at a checkout as well:

```bash
if PYTHONPATH= python3 -c 'import weewx' >/dev/null 2>&1; then
    export WEEWX_PYTHONPATH=bin
else
    export WEEWX_PYTHONPATH=bin:../weewx/src
fi
```

`plugin-loopdata` also adds the station's user package (`~/weewx-data/bin`), which provides
the extensions it depends on.

## Shared config files

`.pylintrc`, `.pylintrc-tests`, `.flake8`, `.coveragerc`, `.codacy.yaml`, and `requirements.txt`
are the same in every extension repository. The canonical copies live in `development-tools/config`:

```bash
configs.sh           # copy them into this repository
configs.sh --check   # report the ones that differ
```

`verify.sh` runs the check, and the analyze-test workflow compares the repository's copies with
`config-ref` (default `v6`) so a stale copy cannot reach CI.

The tests are linted as well, with `.pylintrc-tests`, which turns off the conventions that tests
legitimately break (docstrings, naming, mocks, complexity). `.codacy.yaml` keeps Codacy from
re-linting the tests with its own defaults. `lint.sh` covers
`bin/user/tests` by default; set `WEEWX_TEST_LINT_PATHS=''` to skip it.

## Shared common repositories

A module shared by several extensions, such as `mqttcommon.py` for the `weewx-mqtt` ones, lives in
its own repository and is copied in rather than edited. The extensions still ship the copy (their
`install.py` lists it), so the file stays in each repository and is pulled from the source of truth:

```bash
commonrepos.sh           # copy the shared files in
commonrepos.sh --check   # report the ones that differ
```

`commonrepos.sh` reads `WEEWX_COMMON_REPOS` (the same `<url> <ref>` lines as the workflow's `common-repos`
input) and searches `WEEWX_COMMON_SRC` (default `..`) for each repository's checkout. That may be a
colon-separated list, searched in order for the first match, for repositories that do not share a
parent — for example `WEEWX_COMMON_SRC='..:../../weewx-extensions'` in the `weewx-mqtt` workspace,
where `mqttcommon` sits beside the consumers and `weewx-common` does not. Each repository lists its
files in its own `common-files.txt`. `verify.sh` runs the check, and the analyze-test workflow
compares the copies at the declared ref; a repository that declares nothing is skipped.

## Floating version tags

The versioning workflow keeps `vX`, `vX.Y`, and `latest` in step with each release. To backfill a
repository or repair drift, create the tags from the releases already in the checkout:

```bash
git fetch --tags
tagversions.sh --check   # report missing or stale tags
tagversions.sh --push    # write the tags locally and force-update origin
```

Only final `vX.Y.Z` releases are considered; prereleases are ignored. `--no-latest` leaves `latest`
alone. Pass `-C DIR` to work on a checkout other than the current directory. The script is only
needed for the initial backfill or to repair drift; the workflow maintains the tags after each
release.

The floating `latest` tag is the one to diff the local checkout against, to see what a repository's
changes since its last release are:

```bash
git diff latest..HEAD             # working-tree diff against the last release
git diff --stat latest..HEAD      # summary of what changed since
git diff --name-only latest..HEAD
git log --oneline latest..HEAD     # commits since the last release

```

## Outputs

Reports go to `WEEWX_RESULTS_DIR`, the way CI archives them:

- `results/pylint.txt`, `results/pylint-tests.txt`
- `results/flake8.txt`, `results/flake8-tests.txt`
- `results/unittests.html`, `results/functests.html`, `results/integtests.html`, `results/e2etests.html` (with `WEEWX_HTML=1`)
- `results/coverage/index.html`
- `coverage.xml` in the repository root, for the coverage providers

Add `results/` and `coverage.xml` to the repository's `.gitignore`.

## What is not local

The matrix workflow also runs other Python versions, other weewx versions, and a
`paho-mqtt==1.6.1` job. Those need the workflow itself; use
[ACT](../actions/running-locally/) or `runworkflow.sh` for them.
