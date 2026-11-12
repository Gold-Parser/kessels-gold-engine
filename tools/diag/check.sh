#!/usr/bin/env bash
# Usage: check.sh [--record] -- COMMAND [ARGS...]
# Runs COMMAND with tools/diag/cases as working directory (so the file name shown in the messages is just the
# case name) once per output style and compares stdout (and, for the text style, the exit code) with expected/:
#   --pretty                      -> expected/<case>.out and .code   compiler-style text
#   --diagnostics=json            -> expected/<case>.json            Diagnostic as compact JSON
#   --diagnostics=json-pretty     -> expected/<case>.jsonp           the same, indented
#   --diagnostics=lsp             -> expected/<case>.lsp             LSP Diagnostic (compact)
# Expected files were recorded with the Python reference implementation and reviewed by hand; every other
# language must reproduce them byte for byte.
here="$(cd "$(dirname "$0")" && pwd)"; record=0
[ "$1" = "--record" ] && { record=1; shift; }; [ "$1" = "--" ] && shift
rc=0; tmp="$(mktemp)"; cd "$here/cases" || exit 1
styles=("--pretty:out" "--diagnostics=json:json" "--diagnostics=json-pretty:jsonp" "--diagnostics=lsp:lsp")
for input in *.input does-not-exist.input; do
  name="${input%.input}"
  for style in "${styles[@]}"; do
    flag="${style%%:*}"; ext="${style##*:}"; label="$name"; [ "$ext" = out ] || label="$name ($ext)"
    "$@" "$flag" "$input" >"$tmp" 2>/dev/null; code=$?
    if [ $record = 1 ]; then
      cp "$tmp" "$here/expected/$name.$ext"; [ "$ext" = out ] && echo $code > "$here/expected/$name.code"; continue
    fi
    ok=1; diff -q "$tmp" "$here/expected/$name.$ext" >/dev/null || ok=0
    [ "$ext" = out ] && [ "$code" != "$(cat "$here/expected/$name.code")" ] && ok=0
    if [ $ok = 1 ]; then echo "  ok    $label"; else echo "  FAIL  $label (exit $code)"; diff "$tmp" "$here/expected/$name.$ext" | head -8; rc=1; fi
  done
done
rm -f "$tmp"; exit $rc
