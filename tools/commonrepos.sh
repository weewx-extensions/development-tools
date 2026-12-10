#! /bin/bash
#
#    Copyright (c) 2026 Rich Bell <bellrichm@gmail.com>
#
#    See the file LICENSE.txt for your full rights.
#
#    Copy the files of the shared repositories into this repository, or with
#    --check, report the ones that differ.
#
#    Each shared repository lists the files a consumer carries in its
#    common-files.txt. Only the repositories named in WEEWX_COMMON_REPOS are
#    considered; the copies are shipped (install.py lists them), so they stay in
#    the repository and this only keeps them in step with the source of truth.
#
set -euo pipefail

# The directories searched for each shared repository's checkout, in order.
# WEEWX_COMMON_SRC may name several, separated by ':', for repositories that do
# not share a parent (the weewx-mqtt workspace keeps mqttcommon beside the
# consumers but weewx-common under weewx-extensions). Relative entries are
# relative to the repository root, where this script is run.
SRC_DIRS=${WEEWX_COMMON_SRC:-..}

# The first directory in SRC_DIRS that holds a checkout of the repository.
find_checkout() {
    local name=$1 dir
    local IFS=:
    # shellcheck disable=SC2086  # split on the ':' in IFS, on purpose
    for dir in ${SRC_DIRS}; do
        if [ -n "${dir}" ] && [ -d "${dir}/${name}" ]; then
            printf '%s\n' "${dir}/${name}"
            return 0
        fi
    done
    return 1
}

# The searched directories, for the messages.
searched() {
    local dir out=''
    local IFS=:
    # shellcheck disable=SC2086  # split on the ':' in IFS, on purpose
    for dir in ${SRC_DIRS}; do
        [ -n "${dir}" ] || continue
        out="${out}${out:+, }${dir}"
    done
    printf '%s' "${out}"
}

usage() {
    cat <<'EOF'
Usage: commonrepos.sh [--check]

Copy the files of the shared repositories named in WEEWX_COMMON_REPOS into
this repository, or with --check, report the ones that differ. Each shared
repository lists its files in common-files.txt.

  --check   Report the copies that differ instead of copying.
EOF
}

check=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --check)
            check=1
            ;;
        *)
            echo "commonrepos.sh: unknown argument '$1'." >&2
            usage >&2
            exit 2
            ;;
    esac
    shift
done

REPOS=${WEEWX_COMMON_REPOS:-}
if [ -z "${REPOS//[[:space:]]/}" ]; then
    echo "No common repositories are declared, skipping."
    exit 0
fi

status=0
while read -r url ref; do
    if [ -z "${url}" ]; then
        continue
    fi

    # The workflow's format is '<url> <ref>'; the ref only matters there, the
    # checkout here is whatever the developer has.
    : "${ref}"

    name=${url%/}
    name=${name##*/}
    name=${name%.git}

    if ! repo_dir=$(find_checkout "${name}"); then
        # Only the check may skip: CI compares against the repository, so a
        # contributor without the checkout is not blocked. Copying cannot.
        if [ "${check}" == "1" ]; then
            echo "No ${name} checkout under $(searched), skipping. Set WEEWX_COMMON_SRC to check."
            continue
        fi
        echo "No ${name} checkout under $(searched). Set WEEWX_COMMON_SRC to the checkouts' parent(s)."
        exit 1
    fi

    manifest="${repo_dir}/common-files.txt"

    if [ ! -f "${manifest}" ]; then
        echo "Missing ${manifest}"
        status=1
        continue
    fi

    while read -r file || [ -n "${file}" ]; do
        case "${file}" in
            ''|'#'*) continue ;;
        esac

        if [ "${check}" == "1" ]; then
            if [ ! -f "${file}" ]; then
                echo "${url} declares ${file}, but this repository does not vendor it."
                status=1
                continue
            fi

            if ! diff -u "${repo_dir}/${file}" "${file}"; then
                echo "${file} differs from ${repo_dir}/${file}"
                status=1
            fi
        else
            cp "${repo_dir}/${file}" "${file}"
            echo "Wrote ${file}"
        fi
    done < "${manifest}"
done <<< "${REPOS}"

exit "${status}"
