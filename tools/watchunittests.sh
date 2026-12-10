#! /bin/bash
#
#    Copyright (c) 2025 Rich Bell <bellrichm@gmail.com>
#
#    See the file LICENSE.txt for your full rights.
#
#    Run the unit tests, and again whenever this script, common.sh,
#    unittests.sh, the module, or the tests change.
#
set -euo pipefail

TOOLS_DIR="$(cd "$(dirname "$0")" && pwd -P)"
. "${TOOLS_DIR}/common.sh"

watch_and_run "${TOOLS_DIR}/unittests.sh" \
    "${TOOLS_DIR}/watchunittests.sh" \
    "${TOOLS_DIR}/common.sh" \
    "${TOOLS_DIR}/unittests.sh" \
    "bin/user/${WEEWX_MODULE_NAME}.py" \
    bin/user/tests/unit
