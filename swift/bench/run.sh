#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: swift/bench/run.sh [megabytes] [rounds]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
swiftc="${SWIFTC:-swiftc}"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/lib" "$work/app"
python3 "$root/tools/pgt/pgt_expand.py" "$root/swift/templates/Swift - Kessels - Engine grammar.swift.pgt" "$root/tools/pgt/calc_grammar.json" "$work/app/CalcGrammar.swift"
sed "s/TOKENIZER_ARG/${BENCH_TOKENIZER_ARG:-FlatTables(grammar)}/" "$here/bench.swift" > "$work/app/main.swift"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
"$swiftc" -O -parse-as-library -module-name GoldEngine -emit-module -emit-module-path "$work/lib/GoldEngine.swiftmodule" \
  -emit-library -static -wmo "$root"/swift/Sources/GoldEngine/*.swift -o "$work/lib/libGoldEngine.a" >"$work/build.log" 2>&1 || { tail -20 "$work/build.log"; exit 1; }
"$swiftc" -O -I "$work/lib" -L "$work/lib" -lGoldEngine "$work"/app/*.swift -o "$work/bench" >"$work/build.log" 2>&1 || { tail -20 "$work/build.log"; exit 1; }
"$work/bench" "$work/input" "${2:-5}"
