#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: delphi/bench/run.sh [megabytes=0.5] [rounds=3]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/out"
python3 "$root/tools/pgt/pgt_expand.py" "$root/delphi/templates/Delphi - Kessels - Engine grammar.pas.pgt" "$root/tools/pgt/calc_grammar.json" "$work/CalcGrammar.pas"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-0.5}"
fpc -O3 -Mdelphiunicode -Fi"$root/delphi/src" -Fu"$root/delphi/src" -Fu"$work" -FE"$work/out" -FU"$work/out" "$here/Bench.dpr" >"$work/build.log" 2>&1 || { grep -i "error\|fatal" "$work/build.log"; exit 1; }
"$work/out/Bench" "$work/input" "${2:-3}"
