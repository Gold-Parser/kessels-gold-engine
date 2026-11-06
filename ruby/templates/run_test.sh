#!/usr/bin/env bash
# Expands the Ruby templates for the Calc grammar and checks the generated interpreter against
# the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/$2"; }
expand "Ruby - Kessels - Engine grammar.rb.pgt" Calc_grammar.rb && expand "Ruby - Kessels - Engine template.rb.pgt" Calc.rb || { echo "FAIL ruby templates (expand)"; exit 1; }
"$pgt/check_cases.sh" -- ruby -I "$root/ruby/lib" "$work/Calc.rb" && "$root/tools/diag/check.sh" -- ruby -I "$root/ruby/lib" "$work/Calc.rb" && echo "PASS ruby templates" || { echo "FAIL ruby templates"; exit 1; }
