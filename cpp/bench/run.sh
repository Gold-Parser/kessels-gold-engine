#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: cpp/bench/run.sh [megabytes] [rounds]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
python3 "$root/tools/pgt/pgt_expand.py" "$root/cpp/templates/C++ - Kessels - Engine grammar.hpp.pgt" "$root/tools/pgt/calc_grammar.json" "$work/Calc_grammar.hpp"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
g++ -std=c++20 -O2 -I"$root/cpp/include" -I"$work" "$here/bench.cpp" "$root"/cpp/src/*.cpp -o "$work/bench" && "$work/bench" "$work/input" "${2:-5}"
