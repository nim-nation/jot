#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
"$root/ci/check_fail.sh"
# Tests (incl. examples/run-all.sh) live in run-tests.sh, a separate CI job.
