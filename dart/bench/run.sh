#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: dart/bench/run.sh [megabytes] [rounds]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
python3 "$root/tools/pgt/pgt_expand.py" "$root/dart/templates/Dart - Kessels - Engine grammar.dart.pgt" "$root/tools/pgt/calc_grammar.json" "$work/Calc_grammar.dart"
sed "s/TOKENIZER_ARG/${BENCH_TOKENIZER_ARG:-FlatTables(grammar)}/" "$here/bench.dart" > "$work/bench.dart"
echo "{\"configVersion\": 2, \"packages\": [{\"name\": \"kessels_gold_engine\", \"rootUri\": \"file://$root/dart\", \"packageUri\": \"lib/\"}]}" > "$work/package_config.json"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
dart compile exe --packages="$work/package_config.json" "$work/bench.dart" -o "$work/bench" >"$work/build.log" 2>&1 || { tail -20 "$work/build.log"; exit 1; }
"$work/bench" "$work/input" "${2:-5}"
