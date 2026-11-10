#!/usr/bin/env bash
# Builds the interpreter with g++ and compares every sample with expected/ (Linux, macOS, MSYS2).
# Usage: ./run_tests.sh [path-to-existing-binary]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; cpp="$(cd "$here/../.." && pwd)"
bin="${1:-}"
if [ -z "$bin" ]; then
    bin="$(mktemp -d)/simple"
    "${CXX:-g++}" -std=c++20 -O1 -Wall -Wextra -Wpedantic -Werror -I"$cpp/include" -I"$here" \
        "$here"/main.cpp "$here"/real_simple_visitor.cpp "$cpp"/src/*.cpp -o "$bin" || { echo "FAIL build"; exit 1; }
fi
fail=0
check() {  # name sample input
    got="$("$bin" "$here/samples/$2.txt" < "$here/inputs/$3.in" 2>&1)"
    if [ "$got" = "$(cat "$here/expected/$1.txt")" ]; then echo "  ok    $1"; else echo "  FAIL  $1"; fail=1; fi
}
for n in Countdown have_a_nice_day hello_world miles_Kilometers secret_number silly_sentences; do check $n $n $n; done
check miles_Kilometers_2 miles_Kilometers miles_Kilometers_2
# errors: exit code 1 and a message that names the position
t="$(mktemp -d)"
expect_error() {  # program text, expected message fragment
    printf '%s' "$1" > "$t/p.txt"; out="$("$bin" "$t/p.txt" 2>&1 < /dev/null)"; rc=$?
    if [ $rc -eq 1 ] && [[ "$out" == *"$2"* ]]; then echo "  ok    error: $2"; else echo "  FAIL  error: $2 (rc=$rc: $out)"; fail=1; fi
}
expect_error 'display 1 +' 'unexpected end of input'
expect_error 'display x' "variable 'x' has no value"
expect_error 'display 1 / 0' 'division by zero'
expect_error 'if 1 then display 2 end' 'must be a comparison'
expect_error "display 'a' * 2" "'a' is not a number"
expect_error 'display 1 read x' 'no more input'
[ $fail -eq 0 ] && echo "PASS simple interpreter" || { echo "FAIL simple interpreter"; exit 1; }
