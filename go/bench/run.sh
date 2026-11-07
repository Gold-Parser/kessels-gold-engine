#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input.
# Usage: go/bench/run.sh [megabytes] [rounds] [engine-dir (default: this repo's go/)]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
engine="${3:-$root/go}"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app"
python3 "$root/tools/pgt/pgt_expand.py" "$root/go/templates/Go - Kessels - Engine grammar.go.pgt" "$root/tools/pgt/calc_grammar.json" "$work/app/Calc_grammar.go"
sed "/^\/\/go:build ignore/d" "$here/main.go" > "$work/app/main.go"
printf 'module bench\n\ngo 1.24\n\nrequire github.com/kessels/goldengine v0.0.0\nreplace github.com/kessels/goldengine => %s\n' "$engine" > "$work/app/go.mod"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
export GOFLAGS=-mod=mod GOPROXY=off GOCACHE="$work/cache" GOPATH="$work/gopath"
(cd "$work/app" && go build -o "$work/bench" .) && "$work/bench" "$work/input" "${2:-5}"
