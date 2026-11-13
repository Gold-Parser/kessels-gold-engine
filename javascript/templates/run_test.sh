#!/usr/bin/env bash
# Expands the JavaScript templates for the Calc grammar and checks the generated interpreter
# against the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/$2"; }
expand "JavaScript - Kessels - Engine grammar.js.pgt" CalcGrammar.js && expand "JavaScript - Kessels - Engine template.js.pgt" Calc.js || { echo "FAIL javascript templates (expand)"; exit 1; }
# JSON dump template: the output must be valid JSON equal to the grammar document it was expanded from
expand "JSON.json.pgt" Calc.json && python3 -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1])) == json.load(open(sys.argv[2])) else 1)' "$work/Calc.json" "$pgt/calc_grammar.json" || { echo "FAIL javascript templates (JSON dump)"; exit 1; }
expand "JavaScript - Kessels - Engine ast.js.pgt" CalcAst.js || { echo "FAIL javascript templates (expand ast)"; exit 1; }
cp "$here/ast_test.js" "$work/"
echo '{"type":"module"}' > "$work/package.json"                      # ES modules
mkdir -p "$work/node_modules" && ln -s "$root/javascript" "$work/node_modules/kessels-gold-engine"   # "npm install" of the engine
"$pgt/check_cases.sh" -- node "$work/Calc.js" && "$root/tools/diag/check.sh" -- node "$work/Calc.js" && { [ "$(node "$work/ast_test.js")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL javascript typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } && { python3 "$pgt/pgt_expand.py" "$here/JavaScript - Kessels - Engine grammar.js.pgt" "$pgt/stmts_grammar.json" "$work/StmtsGrammar.js" && python3 "$pgt/pgt_expand.py" "$here/JavaScript - Kessels - Engine grammar.js.pgt" "$pgt/kw_grammar.json" "$work/KwGrammar.js" && cp "$here/recover_test.js" "$work/" && [ "$(node "$work/recover_test.js")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL javascript error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } && echo "PASS javascript templates" || { echo "FAIL javascript templates"; exit 1; }
