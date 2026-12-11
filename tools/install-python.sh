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
Usage: install-python.sh <python-version> [--no-global] [--no-build]

Install the named Python version with pyenv, and the pip dependencies the tools
and extensions need into it. --no-global leaves the pyenv global version
alone. --no-build skips building and only installs the pip dependencies; the
version must already be installed. Run it from $HOME.

  <python-version>   A pyenv version, for example 3.9.13.
  --no-global       Do not set the version as the global pyenv version.
  --no-build        Do not build the version; only install the pip
                    dependencies into an already-installed version.
EOF
}

python_version=''
no_global=0
no_build=0

while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --no-global)
            no_global=1
            ;;
        --no-build)
            no_build=1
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

# Build and pip output is captured and only replayed on failure: both are
# verbose enough to bury the result of a seven-version run.
log_file="$(mktemp "${TMPDIR:-/tmp}/install-python.XXXXXX")" || exit 1
# shellcheck disable=SC2064
trap "rm -f '${log_file}'" EXIT

if [ "${no_build}" -eq 1 ]; then
    if ! PYENV_VERSION="${python_version}" pyenv version-name >/dev/null 2>&1; then
        echo "  error   Python ${python_version} is not installed; --no-build needs an installed version." >&2
        exit 1
    fi
    echo "Skipping build of Python ${python_version} (--no-build)."
else
    echo "Building Python ${python_version} with pyenv."
    # build-pythons.sh is the macOS sqlite/OpenSSL fix; everywhere else a plain
    # pyenv install is correct, so only Darwin goes through it.
    build_status=0
    case "$(uname -s)" in
        Darwin)
            bash "$(dirname "$0")/build-pythons.sh" "${python_version}" >"${log_file}" 2>&1 || build_status=$?
            ;;
        *)
            pyenv install -f "${python_version}" >"${log_file}" 2>&1 || build_status=$?
            ;;
    esac
    if [ "${build_status}" -ne 0 ]; then
        cat "${log_file}" >&2
        echo "  error   building Python ${python_version} failed." >&2
        exit 1
    fi
    # The build's own success lines: pyenv's Installed..., build-pythons' ok:...
    grep -E '^Installed Python|^ok:' "${log_file}" || true
fi

pip_packages='configobj ct3 Pillow paho-mqtt jplephem skyfield boto3 six'

# Meson (numpy >= 2 source builds) needs GCC >= 10.3. Note whether a suitable
# gcc-N (with its g++/gfortran siblings) is installed; the pip step below
# points the build at it when the default gcc is older.
gcc_suitable=0
gcc_candidate=''
for candidate in gcc-14 gcc-13 gcc-12 gcc-11 gcc-10; do
    if ! command -v "${candidate}" >/dev/null 2>&1; then
        continue
    fi
    gcc_version="$("${candidate}" -dumpfullversion 2>/dev/null || "${candidate}" -dumpversion 2>/dev/null)"
    gcc_major="${gcc_version%%.*}"
    gcc_rest="${gcc_version#*.}"
    gcc_minor="${gcc_rest%%.*}"
    case "${gcc_major}" in
        ''|*[!0-9]*) continue ;;
    esac
    case "${gcc_minor}" in
        ''|*[!0-9]*) continue ;;
    esac
    suitable=0
    if [ "${gcc_major}" -gt 10 ]; then
        suitable=1
    fi
    if [ "${gcc_major}" -eq 10 ] && [ "${gcc_minor}" -ge 3 ]; then
        suitable=1
    fi
    if [ "${suitable}" -eq 1 ]; then
        cxx_candidate="g++${candidate#gcc}"
        fc_candidate="gfortran${candidate#gcc}"
        if command -v "${cxx_candidate}" >/dev/null 2>&1 && command -v "${fc_candidate}" >/dev/null 2>&1; then
            gcc_suitable=1
            gcc_candidate="${candidate}"
            break
        fi
    fi
done

# armv7l has no wheels for modern numpy, and its meson build needs
# GCC >= 10.3 and ninja. numpy 1.26 (the last pre-meson release, and the last
# supporting Python 3.12) builds with GCC 10.2 and no ninja, so pin it there.
# Python >= 3.13 needs numpy >= 2: without a suitable GCC there (e.g.
# Raspbian 11 ships only GCC 10.2), drop jplephem and skyfield (skyfield
# would pull both back in) with a warning rather than fail the pip install.
case "$(uname -m)" in
    armv7l|armv6l)
        case "${python_version}" in
            3.9*|3.10*|3.11*|3.12*) pip_packages="numpy==1.26.4 ${pip_packages}" ;;
            3.13*|3.14*|3.15*|3.16*|3.17*|3.18*|3.19*|3.[2-9]*)
                if [ "${gcc_suitable}" -eq 0 ]; then
                    pip_packages="${pip_packages/jplephem skyfield /}"
                    echo "Skipping jplephem and skyfield on armv7l Python ${python_version}: numpy >= 2 needs GCC >= 10.3 (not available here)."
                fi
                ;;
        esac
        ;;
esac

# Short-circuit pip when everything is already installed: pip would only
# re-resolve against the index to reach the same answer. If the check itself
# fails, fall back to the full list.
missing_packages="${pip_packages}"
if missing_packages="$(PIP_PACKAGES="${pip_packages}" PYENV_VERSION="${python_version}" pyenv exec python - <<'PY'
import importlib.metadata as metadata
import os

missing = []
for spec in os.environ["PIP_PACKAGES"].split():
    name = spec.split("==")[0].split("<")[0].split(">")[0]
    try:
        metadata.version(name)
    except metadata.PackageNotFoundError:
        missing.append(spec)
print(" ".join(missing))
PY
)"; then
    :
else
    missing_packages="${pip_packages}"
fi

if [ -z "${missing_packages}" ]; then
    echo "Pip dependencies already installed for ${python_version}, skipping."
else
    # Point pip builds at the suitable GCC found above, unless CC/CXX/FC are
    # already set in the environment.
    if [ "${gcc_suitable}" -eq 1 ] && [ -z "${CC:-}" ] && [ -z "${CXX:-}" ] && [ -z "${FC:-}" ]; then
        CC="${gcc_candidate}"
        CXX="g++${gcc_candidate#gcc}"
        FC="gfortran${gcc_candidate#gcc}"
        export CC CXX FC
        echo "Using ${gcc_candidate} for pip builds (newer than the default GCC)."
    fi
    echo "Installing pip dependencies into ${python_version}."
    # Stream pip's per-package lines as they happen so a long install shows
    # progress; the full log is still captured for the failure report below.
    # shellcheck disable=SC2086  # the missing list is several packages
    PYENV_VERSION="${python_version}" pyenv exec python -m pip install ${missing_packages} 2>&1 \
        | tee "${log_file}" \
        | grep --line-buffered -E '^(Collecting|Downloading|Using cached|Installing collected|Successfully installed|ERROR)|requires .*incompatible\.|requires .*not installed\.'
    pip_status=${PIPESTATUS[0]}
    if [ "${pip_status}" -ne 0 ]; then
        cat "${log_file}" >&2
        # Building Pillow from source (when no wheel fits) needs system headers.
        if grep -Eq 'jpeglib\.h|zlib\.h' "${log_file}"; then
            echo "  hint    Pillow build needs system headers: sudo apt-get install -y libjpeg-dev zlib1g-dev (Debian/Ubuntu)" >&2
        fi
        # Building numpy from source (when no wheel fits) drives a meson
        # build that needs ninja, GCC >= 10.3, gfortran and BLAS/LAPACK.
        if grep -Eiq 'could not find ninja|ninja.*version .*or newer' "${log_file}"; then
            echo "  hint    numpy build needs ninja: sudo apt-get install -y ninja-build (Debian/Ubuntu)" >&2
        fi
        if grep -Eiq 'requires GCC|gfortran|blas|lapack|C compiler.*not found' "${log_file}"; then
            echo "  hint    numpy build needs GCC >= 10.3, gfortran and BLAS/LAPACK: sudo apt-get install -y gcc-12 g++-12 gfortran-12 libblas-dev liblapack-dev pkg-config (Debian 12/Ubuntu 22.04+; older releases: newest gcc-N available)" >&2
        fi
        echo "  error   pip install failed for ${python_version}." >&2
        exit 1
    fi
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
