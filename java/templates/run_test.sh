#!/usr/bin/env bash
# Expands the Java templates for the Calc grammar and checks the generated interpreter against
# the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/$2"; }
expand "Java - Kessels - Engine grammar.java.pgt" CalcGrammar.java && expand "Java - Kessels - Engine template.java.pgt" Calc.java || { echo "FAIL java templates (expand)"; exit 1; }
expand "Java - Kessels - Engine ast.java.pgt" CalcAst.java || { echo "FAIL java templates (expand ast)"; exit 1; }
cp "$here/AstTest.java" "$here/RecoverTest.java" "$work/"
python3 "$pgt/pgt_expand.py" "$here/Java - Kessels - Engine grammar.java.pgt" "$pgt/stmts_grammar.json" "$work/StmtsGrammar.java" && python3 "$pgt/pgt_expand.py" "$here/Java - Kessels - Engine grammar.java.pgt" "$pgt/kw_grammar.json" "$work/KwGrammar.java" || { echo "FAIL java templates (expand stmts)"; exit 1; }
mkdir -p "$work/classes"
javac -Xlint:all,-auxiliaryclass -d "$work/classes" $(find "$root/java/src/main/java/com/kessels/gold/engine" -name '*.java') "$work/CalcGrammar.java" "$work/Calc.java" "$work/CalcAst.java" "$work/AstTest.java" "$work/StmtsGrammar.java" "$work/KwGrammar.java" "$work/RecoverTest.java" "$root/java/docs-samples/TreeDemo.java" "$root/java/docs-samples/AstDemo.java" 2>&1 | grep -v "^Picked up" ; [ "${PIPESTATUS[0]}" = 0 ] || { echo "FAIL java templates (javac)"; exit 1; }
"$pgt/check_cases.sh" -- java -cp "$work/classes" Calc 2>/dev/null && "$root/tools/diag/check.sh" -- java -cp "$work/classes" Calc 2>/dev/null && { [ "$(java -cp "$work/classes" AstTest 2>/dev/null)" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL java typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } && { [ "$(java -cp "$work/classes" RecoverTest 2>/dev/null)" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL java error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } && { for demo in TreeDemo AstDemo; do [ "$(java -cp "$work/classes" $demo 2>/dev/null)" = "$(cat "$root/java/docs-samples/$demo.expected.txt")" ] || { echo "FAIL java documentation sample $demo"; exit 1; }; done; echo "  ok    documentation samples (docs/JAVA_TREE_UTILITIES.md, docs/JAVA_AST_USAGE.md)"; } && echo "PASS java templates" || { echo "FAIL java templates"; exit 1; }
