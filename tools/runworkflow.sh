#! /bin/bash
#
#    Copyright (c) 2026 Rich Bell <bellrichm@gmail.com>
#
#    See the file LICENSE.txt for your full rights.
#
#    Dispatch a workflow on GitHub and watch the run until it finishes.
#
#    Usage: tools/runworkflow.sh <workflow.yml>
#
#    Run it from the repository whose workflow it is (gh uses the current
#    directory), and the workflow must be on that repository's default branch.

set -uo pipefail

usage() {
    cat <<'EOF'
Usage: runworkflow.sh <workflow.yml>

Dispatch the workflow with gh and watch the run it creates until it
finishes. Run it from the repository whose workflow it is, with the workflow
on that repository's default branch.
EOF
}

workflow=''
while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "runworkflow.sh: unknown option '$1'." >&2
            usage >&2
            exit 2
            ;;
        *)
            if [ -n "${workflow}" ]; then
                usage >&2
                exit 2
            fi
            workflow="$1"
            ;;
    esac
    shift
done

if [ -z "${workflow}" ]; then
    echo "runworkflow.sh: a workflow is required." >&2
    usage >&2
    exit 2
fi

# gh workflow run returns the created run's URL; watch that run rather than
# listing for the newest, which can pick up a concurrent run.
if ! run_url="$(gh workflow run "${workflow}")"; then
    echo "runworkflow.sh: dispatching ${workflow} failed." >&2
    exit 1
fi

run_id="$(printf '%s\n' "${run_url}" | sed -n 's|.*/runs/\([0-9][0-9]*\).*|\1|p' | head -1)"
if [ -z "${run_id}" ]; then
    echo "runworkflow.sh: could not determine the run id from: ${run_url}" >&2
    exit 1
fi

exec gh run watch "${run_id}"
