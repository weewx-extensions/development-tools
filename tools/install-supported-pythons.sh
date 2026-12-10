#! /bin/bash
#
#    Copyright (c) 2026 Rich Bell <bellrichm@gmail.com>
#
#    See the file LICENSE.txt for your full rights.
#
# Install the Python versions this project supports with pyenv, by wrapping
# installPython.sh --no-global, which also installs the pip dependencies
# the tools and extensions need into each version.
#
# Usage:
#   install-supported-pythons.sh          # every version in supported-pythons
#   install-supported-pythons.sh 3.14    # only the named versions
#
# Run it from $HOME.
#
# This one is macOS only: installPython.sh builds through build-pythons.sh,
# which needs the Homebrew sqlite keg and otool.

set -uo pipefail

TOOLS_DIR="$(cd "$(dirname "$0")" && pwd -P)"
. "${TOOLS_DIR}/versions.sh" || exit 1

usage() {
    cat <<'EOF'
Usage: install-supported-pythons.sh [<python-version>...]

Install the named Python versions with pyenv, and the pip dependencies the
tools and extensions need into each. With no version, install every version
in supported-pythons. Each version is installed with installPython.sh
--no-global, so the pyenv global version is left alone. Run it from $HOME.

  <python-version>   A pyenv version, for example 3.9.13. May be given
                     several times.
EOF
}

versions=()

while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "install-supported-pythons.sh: unknown option '$1'." >&2
            usage >&2
            exit 2
            ;;
        *)
            versions+=("$1")
            ;;
    esac
    shift
done

if [ "${#versions[@]}" -eq 0 ]; then
    versions=("${WEEWX_PYTHON_MATRIX[@]}")
fi

if ! command -v pyenv >/dev/null 2>&1; then
    echo "install-supported-pythons.sh: pyenv is not installed." >&2
    exit 1
fi

status=0

for version in "${versions[@]}"; do
    echo "Installing ${version} with installPython.sh."
    if ! bash "${TOOLS_DIR}/installPython.sh" "${version}" --no-global; then
        echo "install-supported-pythons.sh: installing ${version} failed." >&2
        status=1
        continue
    fi
done

if [ "${status}" -ne 0 ]; then
    echo "FAILED" >&2
    exit 1
fi

echo "all versions installed"
