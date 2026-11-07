#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: python/bench/run.sh [megabytes=0.5] [rounds=3]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
python3 "$root/tools/pgt/pgt_expand.py" "$root/python/templates/Python - Kessels - Engine grammar.py.pgt" "$root/tools/pgt/calc_grammar.json" "$work/Calc_grammar.py"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-0.5}"
PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$root/python:$work" python3 "$here/bench.py" "$work/input" "${2:-3}"
