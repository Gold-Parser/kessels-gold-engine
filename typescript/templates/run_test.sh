#!/usr/bin/env bash
# Expands the TypeScript templates for the Calc grammar, compiles them (strict) together with the
# engine and checks the generated interpreter against the output of the original C templates.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/$2"; }
expand "TypeScript - Kessels - Engine grammar.ts.pgt" CalcGrammar.ts && expand "TypeScript - Kessels - Engine template.ts.pgt" Calc.ts || { echo "FAIL typescript templates (expand)"; exit 1; }
mkdir -p "$work/engine" && cp -r "$root/typescript/src" "$work/engine/src"
cat > "$work/tsconfig.json" <<'JSON'
{ "compilerOptions": { "target": "ES2022", "module": "NodeNext", "moduleResolution": "NodeNext", "outDir": "out",
    "strict": true, "noUnusedLocals": true, "noUnusedParameters": true, "skipLibCheck": true, "types": ["node"],
    "paths": { "kessels-gold-engine": ["./engine/src/index.ts"], "kessels-gold-engine/tree": ["./engine/src/tree.ts"] } },
  "files": ["Calc.ts", "CalcGrammar.ts", "CalcAst.ts", "ast_test.ts", "StmtsGrammar.ts", "recover_test.ts"] }
JSON
expand "TypeScript - Kessels - Engine ast.ts.pgt" CalcAst.ts || { echo "FAIL typescript templates (expand ast)"; exit 1; }
cp "$here/ast_test.ts" "$here/recover_test.ts" "$work/"
python3 "$pgt/pgt_expand.py" "$here/TypeScript - Kessels - Engine grammar.ts.pgt" "$pgt/stmts_grammar.json" "$work/StmtsGrammar.ts" && python3 "$pgt/pgt_expand.py" "$here/TypeScript - Kessels - Engine grammar.ts.pgt" "$pgt/kw_grammar.json" "$work/KwGrammar.ts" || { echo "FAIL typescript templates (expand stmts)"; exit 1; }
echo '{"type":"module","private":true}' > "$work/package.json"
(cd "$work" && npm install --no-audit --no-fund --silent typescript @types/node >/dev/null 2>&1; npx --no-install tsc) || { echo "FAIL typescript templates (tsc)"; exit 1; }
# runtime resolution of the bare specifier: out/node_modules/kessels-gold-engine -> compiled engine
mkdir -p "$work/out/node_modules" && echo '{"type":"module","exports":{".":"./src/index.js","./tree":"./src/tree.js"}}' > "$work/out/engine/package.json" \
  && ln -s "$work/out/engine" "$work/out/node_modules/kessels-gold-engine"
"$pgt/check_cases.sh" -- node "$work/out/Calc.js" && "$root/tools/diag/check.sh" -- node "$work/out/Calc.js" && { [ "$(node "$work/out/ast_test.js")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL typescript typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } && { [ "$(node "$work/out/recover_test.js")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL typescript error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } && echo "PASS typescript templates" || { echo "FAIL typescript templates"; exit 1; }
