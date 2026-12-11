#! /bin/bash
#
#    Copyright (c) 2026 Rich Bell <bellrichm@gmail.com>
#
#    See the file LICENSE.txt for your full rights.
#
# Install the Python versions this project supports with pyenv, by wrapping
# install-python.sh --no-global, which also installs the pip dependencies
# the tools and extensions need into each version.
#
# Usage:
#   install-supported-pythons.sh          # every version in supported-pythons
#   install-supported-pythons.sh 3.14    # only the named versions
#   install-supported-pythons.sh --force-install  # rebuild installed ones too
#
# Run it from $HOME.

set -uo pipefail

usage() {
    cat <<'EOF'
Usage: install-supported-pythons.sh [<python-version>...]

Install the named Python versions with pyenv, and the pip dependencies the
tools and extensions need into each. With no version, install every version
in supported-pythons. Each version is installed with install-python.sh
--no-global, so the pyenv global version is left alone. A version pyenv
already has gets only its pip dependencies refreshed, unless
--force-install rebuilds it. Run it from $HOME.

  <python-version>   A pyenv version, for example 3.9.13. May be given
                     several times.
  --force-install    Rebuild versions pyenv already has, instead of
                     skipping them.
EOF
}

# Help comes before sourcing versions.sh, so it works even when
# supported-pythons is missing or unreadable.
for arg in "$@"; do
    case "${arg}" in
        -h|--help) usage; exit 0 ;;
    esac
done

TOOLS_DIR="$(cd "$(dirname "$0")" && pwd -P)"
. "${TOOLS_DIR}/versions.sh" || exit 1

versions=()
force_install=0

while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --force-install)
            force_install=1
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

if ! installed_versions="$(pyenv versions --bare 2>/dev/null)"; then
    echo "install-supported-pythons.sh: pyenv versions failed." >&2
    exit 1
fi

# A series entry (3.10) counts as installed when any patch release of it is.
version_installed() {
    local want=$1 have

    # shellcheck disable=SC2086  # split one installed version per line
    for have in ${installed_versions}; do
        case "${have}" in
            "${want}"|"${want}".*) return 0 ;;
        esac
    done
    return 1
}

status=0
installed_count=0
refreshed_count=0

for version in "${versions[@]}"; do
    if [ "${force_install}" -eq 0 ] && version_installed "${version}"; then
        echo "Refreshing pip dependencies for ${version} (already installed)."
        if ! bash "${TOOLS_DIR}/install-python.sh" "${version}" --no-global --no-build; then
            echo "install-supported-pythons.sh: refreshing ${version} failed." >&2
            status=1
            continue
        fi
        refreshed_count=$((refreshed_count + 1))
        continue
    fi
    echo "Installing ${version} with install-python.sh."
    if ! bash "${TOOLS_DIR}/install-python.sh" "${version}" --no-global; then
        echo "install-supported-pythons.sh: installing ${version} failed." >&2
        status=1
        continue
    fi
    installed_count=$((installed_count + 1))
done

if [ "${status}" -ne 0 ]; then
    echo "FAILED" >&2
    exit 1
fi

echo "Done: ${installed_count} installed, ${refreshed_count} pip-refreshed."
