#!/usr/bin/env bash
# Usage: check_cases.sh [--record] -- COMMAND [ARGS...]
# Runs COMMAND once per tools/pgt/cases/*.input (plus a missing-file case), appending the input
# path as the last argument, and compares stdout + exit code with tools/pgt/expected/<case>.{out,code}.
# --record writes the expected files instead (used once with the original C templates).
here="$(cd "$(dirname "$0")" && pwd)"; record=0
[ "$1" = "--record" ] && { record=1; shift; }; [ "$1" = "--" ] && shift
rc=0; tmp="$(mktemp)"
for input in "$here"/cases/*.input does-not-exist.input; do
  name="$(basename "$input" .input)"
  if [ "$name" = does-not-exist ]; then arg="does-not-exist.input"; else arg="$input"; fi
  "$@" "$arg" >"$tmp" 2>/dev/null; code=$?
  if [ $record = 1 ]; then cp "$tmp" "$here/expected/$name.out"; echo $code > "$here/expected/$name.code"; continue; fi
  if diff -q "$tmp" "$here/expected/$name.out" >/dev/null && [ "$code" = "$(cat "$here/expected/$name.code")" ]; then
    echo "  ok    $name"
  else
    echo "  FAIL  $name (exit $code)"; diff "$tmp" "$here/expected/$name.out" | head -6; rc=1
  fi
done
rm -f "$tmp"; exit $rc
