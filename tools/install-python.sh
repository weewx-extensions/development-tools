#! /bin/bash
#
#    Copyright (c) 2026 Rich Bell <bellrichm@gmail.com>
#
#    See the file LICENSE.txt for your full rights.
#
# Install a Python version with pyenv, and the pip dependencies the tools and
# extensions need into it. The dependencies belong to an interpreter, and each
# pyenv version has its own, so they are installed per version rather than once
# for the machine.

set -uo pipefail

usage() {
    cat <<'EOF'
Usage: install-python.sh <python-version> [--no-global]

Install the named Python version with pyenv, and the pip dependencies the tools
and extensions need into it. --no-global leaves the pyenv global version
alone. Run it from $HOME.

  <python-version>   A pyenv version, for example 3.9.13.
  --no-global       Do not set the version as the global pyenv version.
EOF
}

python_version=''
no_global=0

while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --no-global)
            no_global=1
            ;;
        -*)
            echo "install-python.sh: unknown option '$1'." >&2
            usage >&2
            exit 2
            ;;
        *)
            if [ -n "${python_version}" ]; then
                usage >&2
                exit 2
            fi
            python_version="$1"
            ;;
    esac
    shift
done

if [ -z "${python_version}" ]; then
    usage >&2
    exit 2
fi

if ! command -v pyenv >/dev/null 2>&1; then
    echo "  error   pyenv is not installed." >&2
    exit 1
fi

echo "Building Python ${python_version} with pyenv."
# build-pythons.sh is the macOS sqlite/OpenSSL fix; everywhere else a plain
# pyenv install is correct, so only Darwin goes through it.
build_status=0
case "$(uname -s)" in
    Darwin)
        bash "$(dirname "$0")/build-pythons.sh" "${python_version}" || build_status=$?
        ;;
    *)
        pyenv install -f "${python_version}" || build_status=$?
        ;;
esac
if [ "${build_status}" -ne 0 ]; then
    echo "  error   building Python ${python_version} failed." >&2
    exit 1
fi

echo "Installing pip dependencies into ${python_version}."
if ! PYENV_VERSION="${python_version}" pyenv exec python -m pip install configobj ct3 Pillow paho-mqtt jplephem skyfield boto3 six; then
    echo "  error   pip install failed for ${python_version}." >&2
    exit 1
fi

# Last, so a failed pip install does not leave the global pointing at an
# interpreter that is missing its dependencies.
if [ "${no_global}" -eq 0 ]; then
    echo "Setting ${python_version} as the global pyenv version."
    if ! pyenv global "${python_version}"; then
        echo "  error   pyenv global ${python_version} failed." >&2
        exit 1
    fi
fi

echo "Done."
