#!/usr/bin/env bash
# Expands the Zig templates for the Calc grammar, compiles them (zig build-exe) against the engine module and checks
# the generated interpreter against the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
zig="${ZIG:-zig}"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app" "$work/ast" "$work/rec" "$work/bin" "$work/cache"
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/$2" "$work/$3"; }
# build <output> <main file>: the engine is the module "gold", the generated files sit next to the main file
build() { local out=$1 main=$2; "$zig" build-exe --dep gold -Mroot="$main" -Mgold="$root/zig/src/gold.zig" -O ReleaseSafe \
  --cache-dir "$work/cache" --global-cache-dir "$work/cache" -femit-bin="$out" >"$work/build.log" 2>&1 || { tail -30 "$work/build.log"; return 1; }; }
expand "Zig - Kessels - Engine grammar.zig.pgt" calc_grammar.json app/Calc_grammar.zig \
  && expand "Zig - Kessels - Engine template.zig.pgt" calc_grammar.json app/Calc.zig || { echo "FAIL zig templates (expand)"; exit 1; }
build "$work/bin/calc" "$work/app/Calc.zig" || { echo "FAIL zig templates (build)"; exit 1; }
# typed AST + tree utilities: a second program with the grammar, the generated AST and the test
expand "Zig - Kessels - Engine grammar.zig.pgt" calc_grammar.json ast/Calc_grammar.zig \
  && expand "Zig - Kessels - Engine ast.zig.pgt" calc_grammar.json ast/Calc_ast.zig || { echo "FAIL zig templates (expand ast)"; exit 1; }
cp "$here/ast_test.zig" "$work/ast/"
build "$work/bin/ast_test" "$work/ast/ast_test.zig" || { echo "FAIL zig templates (build ast)"; exit 1; }
expand "Zig - Kessels - Engine grammar.zig.pgt" stmts_grammar.json rec/Stmts_grammar.zig \
  && expand "Zig - Kessels - Engine grammar.zig.pgt" kw_grammar.json rec/Kw_grammar.zig \
  && cp "$here/recover_test.zig" "$work/rec/" || { echo "FAIL zig templates (expand stmts)"; exit 1; }
build "$work/bin/recover_test" "$work/rec/recover_test.zig" || { echo "FAIL zig templates (build recover)"; exit 1; }
"$pgt/check_cases.sh" -- "$work/bin/calc" && "$root/tools/diag/check.sh" -- "$work/bin/calc" \
  && { [ "$("$work/bin/ast_test")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL zig typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } \
  && { [ "$("$work/bin/recover_test")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL zig error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } \
  && echo "PASS zig templates" || { echo "FAIL zig templates"; exit 1; }
