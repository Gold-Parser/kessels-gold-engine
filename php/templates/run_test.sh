#!/usr/bin/env bash
# Expands the PHP templates for the Calc grammar and checks the generated interpreter against
# the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/$2"; }
expand "PHP - Kessels - Engine grammar.php.pgt" CalcGrammar.php && expand "PHP - Kessels - Engine template.php.pgt" Calc.php || { echo "FAIL php templates (expand)"; exit 1; }
export GOLD_ENGINE_SRC="$root/php/src"
"$pgt/check_cases.sh" -- php "$work/Calc.php" && "$root/tools/diag/check.sh" -- php "$work/Calc.php" && echo "PASS php templates" || { echo "FAIL php templates"; exit 1; }
