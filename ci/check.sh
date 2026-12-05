#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
"$root/run-tests.sh"
"$root/ci/check_fail.sh"
"$root/examples/run-all.sh"