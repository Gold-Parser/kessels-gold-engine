#!/usr/bin/env bash
# Expands the C++ templates for the Calc grammar, builds them with the engine sources (-Wall -Wextra
# -Wpedantic -Werror) and checks the generated interpreter against the output of the original C templates
# (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/$2"; }
expand "C++ - Kessels - Engine grammar.hpp.pgt" Calc_grammar.hpp && expand "C++ - Kessels - Engine template.cpp.pgt" Calc.cpp || { echo "FAIL cpp templates (expand)"; exit 1; }
cxx="${CXX:-g++}"
"$cxx" -std=c++20 -O1 -Wall -Wextra -Wpedantic -Werror -I"$root/cpp/include" -I"$work" "$work/Calc.cpp" "$root"/cpp/src/*.cpp -o "$work/calc" >"$work/build.log" 2>&1 || { head -30 "$work/build.log"; echo "FAIL cpp templates (build)"; exit 1; }
"$pgt/check_cases.sh" -- "$work/calc" && "$root/tools/diag/check.sh" -- "$work/calc" && echo "PASS cpp templates" || { echo "FAIL cpp templates"; exit 1; }
