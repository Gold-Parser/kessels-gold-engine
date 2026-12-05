#!/usr/bin/env bash
# Expands the Swift templates for the Calc grammar, compiles them (swiftc) against the engine module and checks
# the generated interpreter against the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
swiftc="${SWIFTC:-swiftc}"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/lib" "$work/app" "$work/ast" "$work/rec" "$work/bin"
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/$2" "$work/$3"; }
# the engine as a static library with its module (the generated programs have top-level code in main.swift)
"$swiftc" -O -parse-as-library -module-name GoldEngine -emit-module -emit-module-path "$work/lib/GoldEngine.swiftmodule" \
  -emit-library -static -wmo "$root"/swift/Sources/GoldEngine/*.swift -o "$work/lib/libGoldEngine.a" >"$work/build.log" 2>&1 \
  || { tail -20 "$work/build.log"; echo "FAIL swift templates (engine)"; exit 1; }
build() { local out=$1; shift; "$swiftc" -O -I "$work/lib" -L "$work/lib" -lGoldEngine "$@" -o "$out" >"$work/build.log" 2>&1 || { tail -20 "$work/build.log"; return 1; }; }
expand "Swift - Kessels - Engine grammar.swift.pgt" calc_grammar.json app/CalcGrammar.swift \
  && expand "Swift - Kessels - Engine template.swift.pgt" calc_grammar.json app/main.swift || { echo "FAIL swift templates (expand)"; exit 1; }
build "$work/bin/calc" "$work"/app/*.swift || { echo "FAIL swift templates (build)"; exit 1; }
# typed AST + tree utilities: a second program (main.swift) with the grammar, the generated AST and the test
expand "Swift - Kessels - Engine grammar.swift.pgt" calc_grammar.json ast/CalcGrammar.swift \
  && expand "Swift - Kessels - Engine ast.swift.pgt" calc_grammar.json ast/CalcAst.swift || { echo "FAIL swift templates (expand ast)"; exit 1; }
cp "$here/AstTest.swift" "$work/ast/main.swift"
build "$work/bin/ast_test" "$work"/ast/*.swift || { echo "FAIL swift templates (build ast)"; exit 1; }
expand "Swift - Kessels - Engine grammar.swift.pgt" stmts_grammar.json rec/StmtsGrammar.swift \
  && expand "Swift - Kessels - Engine grammar.swift.pgt" kw_grammar.json rec/KwGrammar.swift \
  && cp "$here/RecoverTest.swift" "$work/rec/main.swift" || { echo "FAIL swift templates (expand stmts)"; exit 1; }
build "$work/bin/recover_test" "$work"/rec/*.swift || { echo "FAIL swift templates (build recover)"; exit 1; }
"$pgt/check_cases.sh" -- "$work/bin/calc" && "$root/tools/diag/check.sh" -- "$work/bin/calc" \
  && { [ "$("$work/bin/ast_test")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL swift typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } \
  && { [ "$("$work/bin/recover_test")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL swift error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } \
  && echo "PASS swift templates" || { echo "FAIL swift templates"; exit 1; }
