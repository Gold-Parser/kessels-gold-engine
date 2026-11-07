#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: javascript/bench/run.sh [megabytes] [rounds]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
python3 "$root/tools/pgt/pgt_expand.py" "$root/javascript/templates/JavaScript - Kessels - Engine grammar.js.pgt" "$root/tools/pgt/calc_grammar.json" "$work/CalcGrammar.js"
cp "$here/bench.js" "$work/bench.js"
echo '{"type":"module"}' > "$work/package.json"
mkdir -p "$work/node_modules" && ln -s "$root/javascript" "$work/node_modules/kessels-gold-engine"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
node "$work/bench.js" "$work/input" "${2:-5}"
