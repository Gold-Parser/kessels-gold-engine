#!/usr/bin/env bash
# Expands the Delphi templates for the Calc grammar, compiles them with Free Pascal (Delphi Unicode mode)
# against the engine units and checks the generated interpreter against the output of the original C
# templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/src" "$work/out"
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/src/$2"; }
expand "Delphi - Kessels - Engine grammar.pas.pgt" CalcGrammar.pas && expand "Delphi - Kessels - Engine template.dpr.pgt" Calc.dpr || { echo "FAIL delphi templates (expand)"; exit 1; }
fpc -Mdelphiunicode -Fi"$root/delphi/src" -Fu"$root/delphi/src" -Fu"$work/src" -FE"$work/out" -FU"$work/out" "$work/src/Calc.dpr" >"$work/build.log" 2>&1 || { grep -i "error\|fatal" "$work/build.log" | head -20; echo "FAIL delphi templates (build)"; exit 1; }
"$pgt/check_cases.sh" -- "$work/out/Calc" && "$root/tools/diag/check.sh" -- "$work/out/Calc" && echo "PASS delphi templates" || { echo "FAIL delphi templates"; exit 1; }

# Typed AST template and tree utilities: build the AST unit, run the test program, compare with the shared oracle.
expand "Delphi - Kessels - Engine ast.pas.pgt" CalcAst.pas || { echo "FAIL delphi ast (expand)"; exit 1; }
cp "$here/ast_test.dpr" "$work/src/AstTest.dpr"
fpc -Mdelphiunicode -Fi"$root/delphi/src" -Fu"$root/delphi/src" -Fu"$work/src" -FE"$work/out" -FU"$work/out" "$work/src/AstTest.dpr" >"$work/ast_build.log" 2>&1 || { grep -i "error\|fatal" "$work/ast_build.log" | head -20; echo "FAIL delphi ast (build)"; exit 1; }
# error recovery: the Stmts grammar and its test program
python3 "$pgt/pgt_expand.py" "$here/Delphi - Kessels - Engine grammar.pas.pgt" "$pgt/stmts_grammar.json" "$work/src/StmtsGrammar.pas" && python3 "$pgt/pgt_expand.py" "$here/Delphi - Kessels - Engine grammar.pas.pgt" "$pgt/kw_grammar.json" "$work/src/KwGrammar.pas" || { echo "FAIL delphi recovery (expand)"; exit 1; }
cp "$here/recover_test.dpr" "$work/src/RecoverTest.dpr"
fpc -Mdelphiunicode -Fi"$root/delphi/src" -Fu"$root/delphi/src" -Fu"$work/src" -FE"$work/out" -FU"$work/out" "$work/src/RecoverTest.dpr" >"$work/rec_build.log" 2>&1 || { grep -i "error\|fatal" "$work/rec_build.log" | head -20; echo "FAIL delphi recovery (build)"; exit 1; }
"$work/out/RecoverTest" >"$work/rec_actual.txt" && diff "$pgt/recover_expected.txt" "$work/rec_actual.txt" && echo "  ok    error recovery (sync tokens)" || { echo "FAIL delphi error recovery"; exit 1; }
"$work/out/AstTest" >"$work/ast_actual.txt" && diff "$pgt/ast_expected.txt" "$work/ast_actual.txt" && echo "PASS delphi ast" || { echo "FAIL delphi ast"; exit 1; }
