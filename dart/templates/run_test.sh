#!/usr/bin/env bash
# Expands the Dart templates for the Calc grammar, compiles them (dart compile exe) against the engine package and checks
# the generated interpreter against the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app" "$work/ast" "$work/rec" "$work/bin"
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/$2" "$work/$3"; }
# package config by hand: no pub, no network
cat > "$work/package_config.json" <<JSON
{"configVersion": 2, "packages": [{"name": "kessels_gold_engine", "rootUri": "file://$root/dart", "packageUri": "lib/"}]}
JSON
build() { local out=$1; shift; dart compile exe --packages="$work/package_config.json" "$@" -o "$out" >"$work/build.log" 2>&1 || { tail -20 "$work/build.log"; return 1; }; }
expand "Dart - Kessels - Engine grammar.dart.pgt" calc_grammar.json app/Calc_grammar.dart \
  && expand "Dart - Kessels - Engine template.dart.pgt" calc_grammar.json app/Calc.dart || { echo "FAIL dart templates (expand)"; exit 1; }
build "$work/bin/calc" "$work/app/Calc.dart" || { echo "FAIL dart templates (build)"; exit 1; }
# typed AST + tree utilities: a second program (its own main) with the grammar, the generated AST and the test
expand "Dart - Kessels - Engine grammar.dart.pgt" calc_grammar.json ast/Calc_grammar.dart \
  && expand "Dart - Kessels - Engine ast.dart.pgt" calc_grammar.json ast/Calc_ast.dart || { echo "FAIL dart templates (expand ast)"; exit 1; }
cp "$here/ast_test.dart" "$work/ast/"
build "$work/bin/ast_test" "$work/ast/ast_test.dart" || { echo "FAIL dart templates (build ast)"; exit 1; }
expand "Dart - Kessels - Engine grammar.dart.pgt" stmts_grammar.json rec/Stmts_grammar.dart \
  && expand "Dart - Kessels - Engine grammar.dart.pgt" kw_grammar.json rec/Kw_grammar.dart \
  && cp "$here/recover_test.dart" "$work/rec/" || { echo "FAIL dart templates (expand stmts)"; exit 1; }
build "$work/bin/recover_test" "$work/rec/recover_test.dart" || { echo "FAIL dart templates (build recover)"; exit 1; }
"$pgt/check_cases.sh" -- "$work/bin/calc" && "$root/tools/diag/check.sh" -- "$work/bin/calc" \
  && { [ "$("$work/bin/ast_test")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL dart typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } \
  && { [ "$("$work/bin/recover_test")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL dart error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } \
  && echo "PASS dart templates" || { echo "FAIL dart templates"; exit 1; }
