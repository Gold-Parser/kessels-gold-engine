#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: java/bench/run.sh [megabytes] [rounds]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
python3 "$root/tools/pgt/pgt_expand.py" "$root/java/templates/Java - Kessels - Engine grammar.java.pgt" "$root/tools/pgt/calc_grammar.json" "$work/CalcGrammar.java"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
mkdir -p "$work/classes"
javac -d "$work/classes" $(find "$root/java/src/main/java/com/kessels/gold/engine" -name '*.java') "$work/CalcGrammar.java" "$here/Bench.java" 2>&1 | grep -v "^Picked up"
java -Xss16m -cp "$work/classes" Bench "$work/input" "${2:-5}"
