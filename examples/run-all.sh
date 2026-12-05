#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
nimony=${NIMONY:-nimony}
cd "$root"
for f in examples/*.nim; do
  echo "== $f"
  "$nimony" c -r "$f"
done