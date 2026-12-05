#!/usr/bin/env bash
# Expands the C11 templates for the Calc grammar, compiles them with the engine and checks the generated interpreter
# against the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
cc="${CC:-cc}"; flags=(-std=c11 -O1 -Wall -Wextra -Wpedantic -Werror "-I$root/c/include" "-I$root/c/src")
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app" "$work/ast" "$work/rec"
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/$2" "$work/$3"; }
fail() { echo "FAIL c templates ($1)"; exit 1; }
sources=("$root"/c/src/*.c)
expand "C11 - Kessels - Engine grammar.h.pgt" calc_grammar.json app/Calc_grammar.h \
  && expand "C11 - Kessels - Engine template.c.pgt" calc_grammar.json app/Calc.c || fail expand
"$cc" "${flags[@]}" -I"$work/app" "$work/app/Calc.c" "${sources[@]}" -o "$work/calc" 2>"$work/build.log" || { tail -30 "$work/build.log"; fail build; }
# typed AST + tree utilities
expand "C11 - Kessels - Engine grammar.h.pgt" calc_grammar.json ast/Calc_grammar.h \
  && expand "C11 - Kessels - Engine ast.h.pgt" calc_grammar.json ast/Calc_ast.h || fail "expand ast"
"$cc" "${flags[@]}" -I"$work/ast" "$here/ast_test.c" "${sources[@]}" -o "$work/ast_test" 2>"$work/build.log" || { tail -30 "$work/build.log"; fail "build ast"; }
# error recovery: the two grammar headers define the same static names, so each gets its own translation unit
expand "C11 - Kessels - Engine grammar.h.pgt" stmts_grammar.json rec/Stmts_grammar.h \
  && expand "C11 - Kessels - Engine grammar.h.pgt" kw_grammar.json rec/Kw_grammar.h || fail "expand stmts"
printf '#include "Stmts_grammar.h"\nconst GoldGrammar *stmts_create(void) { return Stmts_grammar_create(); }\n' >"$work/rec/stmts_tables.c"
printf '#include "Kw_grammar.h"\nconst GoldGrammar *kw_create(void) { return Kw_grammar_create(); }\n' >"$work/rec/kw_tables.c"
"$cc" "${flags[@]}" -I"$work/rec" "$here/recover_test.c" "$work/rec/stmts_tables.c" "$work/rec/kw_tables.c" "${sources[@]}" \
  -o "$work/recover_test" 2>"$work/build.log" || { tail -30 "$work/build.log"; fail "build recover"; }
"$pgt/check_cases.sh" -- "$work/calc" && "$root/tools/diag/check.sh" -- "$work/calc" \
  && { [ "$("$work/ast_test")" = "$(cat "$pgt/ast_expected.txt")" ] || fail "typed AST"; echo "  ok    typed AST (evaluator + visitor)"; } \
  && { [ "$("$work/recover_test")" = "$(cat "$pgt/recover_expected.txt")" ] || fail "error recovery"; echo "  ok    error recovery (sync tokens)"; } \
  && echo "PASS c templates" || { echo "FAIL c templates"; exit 1; }
