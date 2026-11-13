#!/usr/bin/env bash
# Expands the Ruby templates for the Calc grammar and checks the generated interpreter against
# the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/$2"; }
expand "Ruby - Kessels - Engine grammar.rb.pgt" Calc_grammar.rb && expand "Ruby - Kessels - Engine template.rb.pgt" Calc.rb || { echo "FAIL ruby templates (expand)"; exit 1; }
expand "Ruby - Kessels - Engine ast.rb.pgt" Calc_ast.rb || { echo "FAIL ruby templates (expand ast)"; exit 1; }
cp "$here/ast_test.rb" "$work/"
"$pgt/check_cases.sh" -- ruby -I "$root/ruby/lib" "$work/Calc.rb" && "$root/tools/diag/check.sh" -- ruby -I "$root/ruby/lib" "$work/Calc.rb" && { [ "$(ruby -I "$root/ruby/lib" "$work/ast_test.rb")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL ruby typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } && { python3 "$pgt/pgt_expand.py" "$here/Ruby - Kessels - Engine grammar.rb.pgt" "$pgt/stmts_grammar.json" "$work/Stmts_grammar.rb" && python3 "$pgt/pgt_expand.py" "$here/Ruby - Kessels - Engine grammar.rb.pgt" "$pgt/kw_grammar.json" "$work/Kw_grammar.rb" && cp "$here/recover_test.rb" "$work/" && [ "$(ruby -I "$root/ruby/lib" "$work/recover_test.rb")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL ruby error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } && echo "PASS ruby templates" || { echo "FAIL ruby templates"; exit 1; }
