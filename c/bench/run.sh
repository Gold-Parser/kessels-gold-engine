#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: c/bench/run.sh [megabytes] [rounds]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
python3 "$root/tools/pgt/pgt_expand.py" "$root/c/templates/C11 - Kessels - Engine grammar.h.pgt" "$root/tools/pgt/calc_grammar.json" "$work/Calc_grammar.h"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
"${CC:-cc}" -std=c11 -O2 -I"$work" -I"$root/c/include" -I"$root/c/src" "$here/bench.c" "$root"/c/src/*.c -o "$work/bench" || exit 1
"$work/bench" "$work/input" "${2:-5}"
