#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: rust/bench/run.sh [megabytes] [rounds]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app/src"
python3 "$root/tools/pgt/pgt_expand.py" "$root/rust/templates/Rust - Kessels - Engine grammar.rs.pgt" "$root/tools/pgt/calc_grammar.json" "$work/app/src/Calc_grammar.rs"
cp "$here/main.rs" "$work/app/src/main.rs"
printf '[package]\nname = "bench"\nversion = "0.1.0"\nedition = "2021"\n[dependencies]\ngold_engine = { path = "%s/rust" }\n[profile.release]\ndebug = false\n' "$root" > "$work/app/Cargo.toml"
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
(cd "$work/app" && CARGO_TARGET_DIR="$work/target" RUSTFLAGS="-A non_snake_case -A non_upper_case_globals -A dead_code" cargo build --release --offline -q) && "$work/target/release/bench" "$work/input" "${2:-5}"
