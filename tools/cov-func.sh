#! /bin/bash
#
#    Copyright (c) 2026 Rich Bell <bellrichm@gmail.com>
#
#    See the file LICENSE.txt for your full rights.
#
#    Measure the function tests' coverage, and emit the reports the CI uploads.
#
set -euo pipefail

. "$(cd "$(dirname "$0")" && pwd -P)/common.sh"

suite_dir=bin/user/tests/func
if [ ! -d "${suite_dir}" ]; then
    echo "Skipping coverage, ${suite_dir} does not exist."
    exit 0
fi

# Emit the reports even when the tests fail, then exit with their status.
status=0
coverage run --branch -m pytest "${suite_dir}" || status=$?

mkdir -p "${WEEWX_RESULTS_DIR}"
coverage html --include 'bin/user/*.py' --omit bin/user/__init__.py -d "${WEEWX_RESULTS_DIR}/coverage"
coverage xml --include 'bin/user/*.py' --omit bin/user/__init__.py

exit "${status}"
