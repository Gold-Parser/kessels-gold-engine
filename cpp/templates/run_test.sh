#!/usr/bin/env bash
# Expands the C++ templates for the Calc grammar, builds them with the engine sources (-Wall -Wextra
# -Wpedantic -Werror) and checks the generated interpreter against the output of the original C templates
# (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/$2"; }
expand "C++ - Kessels - Engine grammar.hpp.pgt" Calc_grammar.hpp && expand "C++ - Kessels - Engine template.cpp.pgt" Calc.cpp || { echo "FAIL cpp templates (expand)"; exit 1; }
cxx="${CXX:-g++}"
"$cxx" -std=c++20 -O1 -Wall -Wextra -Wpedantic -Werror -I"$root/cpp/include" -I"$work" "$work/Calc.cpp" "$root"/cpp/src/*.cpp -o "$work/calc" >"$work/build.log" 2>&1 || { head -30 "$work/build.log"; echo "FAIL cpp templates (build)"; exit 1; }
# typed AST + tree utilities
expand "C++ - Kessels - Engine ast.hpp.pgt" Calc_ast.hpp || { echo "FAIL cpp templates (expand ast)"; exit 1; }
python3 "$pgt/pgt_expand.py" "$here/C++ - Kessels - Engine grammar.hpp.pgt" "$pgt/stmts_grammar.json" "$work/Stmts_grammar.hpp" && python3 "$pgt/pgt_expand.py" "$here/C++ - Kessels - Engine grammar.hpp.pgt" "$pgt/kw_grammar.json" "$work/Kw_grammar.hpp" || { echo "FAIL cpp templates (expand stmts)"; exit 1; }
cp "$here/recover_test.cpp" "$work/"
"$cxx" -std=c++20 -O1 -Wall -Wextra -Wpedantic -Werror -I"$root/cpp/include" -I"$work" "$work/recover_test.cpp" "$root"/cpp/src/*.cpp -o "$work/recover_test" >"$work/build-rec.log" 2>&1 || { head -30 "$work/build-rec.log"; echo "FAIL cpp templates (build recover)"; exit 1; }
cp "$here/ast_test.cpp" "$work/"
"$cxx" -std=c++20 -O1 -Wall -Wextra -Wpedantic -Werror -I"$root/cpp/include" -I"$work" "$work/ast_test.cpp" "$root"/cpp/src/*.cpp -o "$work/ast_test" >"$work/build-ast.log" 2>&1 || { head -30 "$work/build-ast.log"; echo "FAIL cpp templates (build ast)"; exit 1; }
"$pgt/check_cases.sh" -- "$work/calc" && "$root/tools/diag/check.sh" -- "$work/calc" && { [ "$("$work/ast_test")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL cpp typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } && { [ "$("$work/recover_test")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL cpp error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } && echo "PASS cpp templates" || { echo "FAIL cpp templates"; exit 1; }
