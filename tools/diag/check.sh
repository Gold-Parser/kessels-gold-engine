#!/usr/bin/env bash
# Usage: check.sh [--record] -- COMMAND [ARGS...]
# Runs "COMMAND --pretty <case>.input" with tools/diag/cases as working directory (so the file name printed in
# the messages is just the case name) and compares stdout + exit code with expected/<case>.{out,code}.
# Expected files were recorded with the Python reference implementation and reviewed by hand; every other
# language must reproduce them byte for byte.
here="$(cd "$(dirname "$0")" && pwd)"; record=0
[ "$1" = "--record" ] && { record=1; shift; }; [ "$1" = "--" ] && shift
rc=0; tmp="$(mktemp)"; cd "$here/cases" || exit 1
for input in *.input does-not-exist.input; do
  name="${input%.input}"
  "$@" --pretty "$input" >"$tmp" 2>/dev/null; code=$?
  if [ $record = 1 ]; then cp "$tmp" "$here/expected/$name.out"; echo $code > "$here/expected/$name.code"; continue; fi
  if diff -q "$tmp" "$here/expected/$name.out" >/dev/null && [ "$code" = "$(cat "$here/expected/$name.code")" ]; then
    echo "  ok    $name"
  else
    echo "  FAIL  $name (exit $code)"; diff "$tmp" "$here/expected/$name.out" | head -8; rc=1
  fi
done
rm -f "$tmp"; exit $rc
