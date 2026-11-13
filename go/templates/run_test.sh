#!/usr/bin/env bash
# Expands the Go templates for the Calc grammar, builds them against the engine module and checks the
# generated interpreter against the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app"
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/app/$2"; }
expand "Go - Kessels - Engine grammar.go.pgt" Calc_grammar.go && expand "Go - Kessels - Engine template.go.pgt" Calc.go || { echo "FAIL go templates (expand)"; exit 1; }
cat > "$work/app/go.mod" <<MOD
module calc

go 1.24

require github.com/kessels/goldengine v0.0.0
replace github.com/kessels/goldengine => $root/go
MOD
export GOFLAGS=-mod=mod GOPROXY=off GOCACHE="$work/cache" GOPATH="$work/gopath"
# typed AST + tree utilities: a second module with the grammar, the generated AST and the test
mkdir -p "$work/ast"
python3 "$pgt/pgt_expand.py" "$here/Go - Kessels - Engine grammar.go.pgt" "$pgt/calc_grammar.json" "$work/ast/Calc_grammar.go" \
  && python3 "$pgt/pgt_expand.py" "$here/Go - Kessels - Engine ast.go.pgt" "$pgt/calc_grammar.json" "$work/ast/Calc_ast.go" || { echo "FAIL go templates (expand ast)"; exit 1; }
cp "$here/ast_test.go" "$work/ast/main.go"; sed 's/^module calc/module asttest/' "$work/app/go.mod" > "$work/ast/go.mod"
(cd "$work/ast" &&  go vet ./... && go build -o "$work/asttest" .) >"$work/build-ast.log" 2>&1 || { tail -30 "$work/build-ast.log"; echo "FAIL go templates (build ast)"; exit 1; }
mkdir -p "$work/rec"
python3 "$pgt/pgt_expand.py" "$here/Go - Kessels - Engine grammar.go.pgt" "$pgt/stmts_grammar.json" "$work/rec/Stmts_grammar.go" && python3 "$pgt/pgt_expand.py" "$here/Go - Kessels - Engine grammar.go.pgt" "$pgt/kw_grammar.json" "$work/rec/Kw_grammar.go.tmp" && mkdir -p "$work/rec/kw" && sed 's/^package main/package kw/' "$work/rec/Kw_grammar.go.tmp" > "$work/rec/kw/Kw_grammar.go" && rm "$work/rec/Kw_grammar.go.tmp" || { echo "FAIL go templates (expand stmts)"; exit 1; }
cp "$here/recover_test.go" "$work/rec/main.go"; sed 's/^module calc/module rectest/' "$work/app/go.mod" > "$work/rec/go.mod"
(cd "$work/rec" && go vet ./... && go build -o "$work/rectest" .) >"$work/build-rec.log" 2>&1 || { tail -30 "$work/build-rec.log"; echo "FAIL go templates (build recover)"; exit 1; }
(cd "$work/app" && go vet ./... && go build -o "$work/calc" . ) >"$work/build.log" 2>&1 || { tail -30 "$work/build.log"; echo "FAIL go templates (build)"; exit 1; }
"$pgt/check_cases.sh" -- "$work/calc" && "$root/tools/diag/check.sh" -- "$work/calc" && { [ "$("$work/asttest")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL go typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } && { [ "$("$work/rectest")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL go error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } && echo "PASS go templates" || { echo "FAIL go templates"; exit 1; }
