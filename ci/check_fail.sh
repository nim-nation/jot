#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
nimony=${NIMONY:-nimony}
cd "$root"
failed=0
for t in tests/fail/*.nim; do
  echo "== expected failure: $t"
  out=$(mktemp)
  if "$nimony" c "$t" >"$out" 2>&1; then
    echo "expected a compile error, but it compiled: $t"
    failed=1
  else
    if grep -q "Error" "$out"; then
      echo "ok (failed as expected)"
    else
      echo "failed without a compiler diagnostic:"
      cat "$out"
      failed=1
    fi
  fi
  rm -f "$out"
done
exit "$failed"