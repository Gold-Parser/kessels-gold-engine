#!/usr/bin/env bash
# Expands the D templates for the Calc grammar, builds them with the engine sources (LDC) and checks the
# generated interpreter against the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
src=("$root"/d/source/gold/engine/*.d)
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/$2" "$work/$3"; }
build() { ldc2 -w -O -I"$root/d/source" "${src[@]}" "$@" >"$work/build.log" 2>&1 || { tail -20 "$work/build.log"; return 1; }; }
mkdir -p "$work/app" "$work/ast" "$work/rec" "$work/bin"
expand "D - Kessels - Engine grammar.d.pgt" calc_grammar.json app/Calc_grammar.d \
  && expand "D - Kessels - Engine template.d.pgt" calc_grammar.json app/Calc.d || { echo "FAIL d templates (expand)"; exit 1; }
build "$work/app/Calc.d" "$work/app/Calc_grammar.d" -of="$work/bin/calc" -od="$work/app" || { echo "FAIL d templates (build)"; exit 1; }
# typed AST + tree utilities: a second program (its own main) with the grammar, the generated AST and the test
expand "D - Kessels - Engine grammar.d.pgt" calc_grammar.json ast/Calc_grammar.d \
  && expand "D - Kessels - Engine ast.d.pgt" calc_grammar.json ast/Calc_ast.d || { echo "FAIL d templates (expand ast)"; exit 1; }
cp "$here/ast_test.d" "$work/ast/"
build -I"$work/ast" "$work/ast/ast_test.d" "$work/ast/Calc_grammar.d" "$work/ast/Calc_ast.d" -of="$work/bin/ast_test" -od="$work/ast" || { echo "FAIL d templates (build ast)"; exit 1; }
expand "D - Kessels - Engine grammar.d.pgt" stmts_grammar.json rec/Stmts_grammar.d \
  && expand "D - Kessels - Engine grammar.d.pgt" kw_grammar.json rec/Kw_grammar.d \
  && cp "$here/recover_test.d" "$work/rec/" || { echo "FAIL d templates (expand stmts)"; exit 1; }
build -I"$work/rec" "$work/rec/recover_test.d" "$work/rec/Stmts_grammar.d" "$work/rec/Kw_grammar.d" -of="$work/bin/recover_test" -od="$work/rec" || { echo "FAIL d templates (build recover)"; exit 1; }
"$pgt/check_cases.sh" -- "$work/bin/calc" && "$root/tools/diag/check.sh" -- "$work/bin/calc" \
  && { [ "$("$work/bin/ast_test")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL d typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } \
  && { [ "$("$work/bin/recover_test")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL d error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } \
  && echo "PASS d templates" || { echo "FAIL d templates"; exit 1; }
