#!/usr/bin/env bash
# Expands the Python templates for the Calc grammar and checks the generated interpreter against
# the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/$2"; }
expand "Python - Kessels - Engine grammar.py.pgt" Calc_grammar.py && expand "Python - Kessels - Engine template.py.pgt" Calc.py || { echo "FAIL python templates (expand)"; exit 1; }
expand "Python - Kessels - Engine ast.py.pgt" Calc_ast.py || { echo "FAIL python templates (expand ast)"; exit 1; }
export PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$root/python"
"$pgt/check_cases.sh" -- python3 "$work/Calc.py" && "$root/tools/diag/check.sh" -- python3 "$work/Calc.py" && { cp "$here/ast_test.py" "$work/"; [ "$(cd "$work" && python3 ast_test.py)" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL python typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } && { python3 "$pgt/pgt_expand.py" "$here/Python - Kessels - Engine grammar.py.pgt" "$pgt/stmts_grammar.json" "$work/Stmts_grammar.py" && python3 "$pgt/pgt_expand.py" "$here/Python - Kessels - Engine grammar.py.pgt" "$pgt/kw_grammar.json" "$work/Kw_grammar.py" && cp "$here/recover_test.py" "$work/" && [ "$(cd "$work" && python3 recover_test.py)" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL python error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } && echo "PASS python templates" || { echo "FAIL python templates"; exit 1; }
