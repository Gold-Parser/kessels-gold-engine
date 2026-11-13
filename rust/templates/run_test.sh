#!/usr/bin/env bash
# Expands the Rust templates for the Calc grammar, builds them against the engine crate and checks the
# generated interpreter against the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app/src"
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/app/src/$2"; }
expand "Rust - Kessels - Engine grammar.rs.pgt" Calc_grammar.rs && expand "Rust - Kessels - Engine template.rs.pgt" main.rs || { echo "FAIL rust templates (expand)"; exit 1; }
cat > "$work/app/Cargo.toml" <<TOML
[package]
name = "calc"
version = "0.1.0"
edition = "2021"
[dependencies]
gold_engine = { path = "$root/rust" }
TOML
(cd "$work/app" && CARGO_TARGET_DIR="$work/target" RUSTFLAGS="-D warnings" cargo build --release --offline -q >"$work/build.log" 2>&1) || { tail -30 "$work/build.log"; echo "FAIL rust templates (build)"; exit 1; }
# typed AST + tree utilities: a second package with the grammar, the generated AST and the test
mkdir -p "$work/ast/src"
python3 "$pgt/pgt_expand.py" "$here/Rust - Kessels - Engine grammar.rs.pgt" "$pgt/calc_grammar.json" "$work/ast/src/Calc_grammar.rs" \
  && python3 "$pgt/pgt_expand.py" "$here/Rust - Kessels - Engine ast.rs.pgt" "$pgt/calc_grammar.json" "$work/ast/src/Calc_ast.rs" || { echo "FAIL rust templates (expand ast)"; exit 1; }
cp "$here/ast_test.rs" "$work/ast/src/main.rs"; sed 's/name = "calc"/name = "ast_test"/' "$work/app/Cargo.toml" > "$work/ast/Cargo.toml"
(cd "$work/ast" && CARGO_TARGET_DIR="$work/target" RUSTFLAGS="-D warnings" cargo build --release --offline -q >"$work/build.log" 2>&1) || { tail -30 "$work/build.log"; echo "FAIL rust templates (build ast)"; exit 1; }
# error recovery: a third package with the Stmts grammar
mkdir -p "$work/rec/src"
python3 "$pgt/pgt_expand.py" "$here/Rust - Kessels - Engine grammar.rs.pgt" "$pgt/stmts_grammar.json" "$work/rec/src/Stmts_grammar.rs" && python3 "$pgt/pgt_expand.py" "$here/Rust - Kessels - Engine grammar.rs.pgt" "$pgt/kw_grammar.json" "$work/rec/src/Kw_grammar.rs" || { echo "FAIL rust templates (expand stmts)"; exit 1; }
cp "$here/recover_test.rs" "$work/rec/src/main.rs"; sed 's/name = "calc"/name = "recover_test"/' "$work/app/Cargo.toml" > "$work/rec/Cargo.toml"
(cd "$work/rec" && CARGO_TARGET_DIR="$work/target" RUSTFLAGS="-D warnings" cargo build --release --offline -q >"$work/build.log" 2>&1) || { tail -30 "$work/build.log"; echo "FAIL rust templates (build recover)"; exit 1; }
"$pgt/check_cases.sh" -- "$work/target/release/calc" && "$root/tools/diag/check.sh" -- "$work/target/release/calc" && { [ "$("$work/target/release/ast_test")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL rust typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } && { [ "$("$work/target/release/recover_test")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL rust error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } && echo "PASS rust templates" || { echo "FAIL rust templates"; exit 1; }
