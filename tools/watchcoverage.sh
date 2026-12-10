#! /bin/bash
#
#    Copyright (c) 2025 Rich Bell <bellrichm@gmail.com>
#
#    See the file LICENSE.txt for your full rights.
#
#    Report coverage, and again whenever this script, common.sh, coverage.sh,
#    the module, or the unit tests change.
#
set -euo pipefail

TOOLS_DIR="$(cd "$(dirname "$0")" && pwd -P)"
. "${TOOLS_DIR}/common.sh"

watch_and_run "${TOOLS_DIR}/coverage.sh" \
    "${TOOLS_DIR}/watchcoverage.sh" \
    "${TOOLS_DIR}/common.sh" \
    "${TOOLS_DIR}/coverage.sh" \
    "bin/user/${WEEWX_MODULE_NAME}.py" \
    bin/user/tests/unit
