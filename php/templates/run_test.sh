#!/usr/bin/env bash
# Expands the PHP templates for the Calc grammar and checks the generated interpreter against
# the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/$2"; }
expand "PHP - Kessels - Engine grammar.php.pgt" CalcGrammar.php && expand "PHP - Kessels - Engine template.php.pgt" Calc.php || { echo "FAIL php templates (expand)"; exit 1; }
expand "PHP - Kessels - Engine ast.php.pgt" CalcAst.php || { echo "FAIL php templates (expand ast)"; exit 1; }
cp "$here/ast_test.php" "$work/"
export GOLD_ENGINE_SRC="$root/php/src"
"$pgt/check_cases.sh" -- php "$work/Calc.php" && "$root/tools/diag/check.sh" -- php "$work/Calc.php" && { [ "$(php "$work/ast_test.php")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL php typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } && { python3 "$pgt/pgt_expand.py" "$here/PHP - Kessels - Engine grammar.php.pgt" "$pgt/stmts_grammar.json" "$work/StmtsGrammar.php" && python3 "$pgt/pgt_expand.py" "$here/PHP - Kessels - Engine grammar.php.pgt" "$pgt/kw_grammar.json" "$work/KwGrammar.php" && cp "$here/recover_test.php" "$work/" && [ "$(php "$work/recover_test.php")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL php error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } && echo "PASS php templates" || { echo "FAIL php templates"; exit 1; }
