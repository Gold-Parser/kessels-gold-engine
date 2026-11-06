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
(cd "$work/app" && go vet ./... && go build -o "$work/calc" . ) >"$work/build.log" 2>&1 || { tail -30 "$work/build.log"; echo "FAIL go templates (build)"; exit 1; }
"$pgt/check_cases.sh" -- "$work/calc" && "$root/tools/diag/check.sh" -- "$work/calc" && echo "PASS go templates" || { echo "FAIL go templates"; exit 1; }
