#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: zig/bench/run.sh [megabytes] [rounds]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
zig="${ZIG:-zig}"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/cache"
python3 "$root/tools/pgt/pgt_expand.py" "$root/zig/templates/Zig - Kessels - Engine grammar.zig.pgt" "$root/tools/pgt/calc_grammar.json" "$work/Calc_grammar.zig"
# BENCH_TOKENIZER_ARG: the tables value handed to the tokenizer (the default: flat tables of the grammar)
sed "s/&TOKENIZER_ARG/${BENCH_TOKENIZER_ARG:-\&parser.tables}/" "$here/bench.zig" > "$work/bench.zig"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
"$zig" build-exe --dep gold -Mroot="$work/bench.zig" -Mgold="$root/zig/src/gold.zig" -O ReleaseFast \
  --cache-dir "$work/cache" --global-cache-dir "$work/cache" -femit-bin="$work/bench" >"$work/build.log" 2>&1 || { tail -20 "$work/build.log"; exit 1; }
"$work/bench" "$work/input" "${2:-5}"
