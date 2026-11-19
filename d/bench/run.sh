#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: d/bench/run.sh [megabytes] [rounds]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
python3 "$root/tools/pgt/pgt_expand.py" "$root/d/templates/D - Kessels - Engine grammar.d.pgt" "$root/tools/pgt/calc_grammar.json" "$work/Calc_grammar.d"
sed "s/TOKENIZER_ARG/${BENCH_TOKENIZER_ARG:-new FlatTables(grammar)}/" "$here/bench.d" > "$work/bench.d"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
ldc2 -O3 -release -I"$root/d/source" "$root"/d/source/gold/engine/*.d "$work/bench.d" "$work/Calc_grammar.d" -of="$work/bench" -od="$work" >"$work/build.log" 2>&1 || { tail -20 "$work/build.log"; exit 1; }
"$work/bench" "$work/input" "${2:-5}"
