#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: php/bench/run.sh [megabytes=0.5] [rounds=3]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
python3 "$root/tools/pgt/pgt_expand.py" "$root/php/templates/PHP - Kessels - Engine grammar.php.pgt" "$root/tools/pgt/calc_grammar.json" "$work/CalcGrammar.php"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-0.5}"
php -d memory_limit=2G "$here/bench.php" "$work" "$work/input" "${2:-3}"
