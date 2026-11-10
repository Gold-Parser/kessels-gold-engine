#!/usr/bin/env bash
# Builds the interpreter with g++ and compares every sample with expected/ (Linux, macOS, MSYS2).
# Usage: ./run_tests.sh [path-to-existing-binary]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; cpp="$(cd "$here/../.." && pwd)"
bin="${1:-}"
if [ -z "$bin" ]; then
    bin="$(mktemp -d)/simple"
    "${CXX:-g++}" -std=c++20 -O1 -Wall -Wextra -Wpedantic -Werror -I"$cpp/include" -I"$here" \
        "$here"/main.cpp "$here"/real_simple_visitor.cpp "$here"/simple_debugger.cpp "$here"/x64_generator.cpp "$cpp"/src/*.cpp -o "$bin" || { echo "FAIL build"; exit 1; }
fi
fail=0
check() {  # name sample input
    got="$("$bin" "$here/samples/$2.txt" < "$here/inputs/$3.in" 2>&1)"
    if [ "$got" = "$(cat "$here/expected/$1.txt")" ]; then echo "  ok    $1"; else echo "  FAIL  $1"; fail=1; fi
}
for n in Countdown features have_a_nice_day hello_world miles_Kilometers secret_number silly_sentences; do check $n $n $n; done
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
# --recover: several errors at once, the program is not run
printf 'display 1 +\ndisplay (2\ndisplay 3 $ 4\nassign = 5\ndisplay 6\n' > "$t/r.txt"
out="$("$bin" --recover "$t/r.txt" 2>&1 < /dev/null)"; rc=$?
if [ $rc -eq 1 ] && [[ "$out" == *"5 errors found"* ]]; then echo "  ok    --recover reports 5 errors"; else echo "  FAIL  --recover ($rc: $out)"; fail=1; fi
out="$("$bin" "$t/r.txt" 2>&1 < /dev/null)"
if [[ "$out" != *"errors found"* ]]; then echo "  ok    without --recover only the first error"; else echo "  FAIL  no-recover"; fail=1; fi
printf 'display 1\n' > "$t/g.txt"
if [ "$("$bin" --recover "$t/g.txt" 2>&1)" = "1" ]; then echo "  ok    --recover on a valid program runs it"; else echo "  FAIL  --recover valid"; fail=1; fi
# --debug: scripted sessions (commands and the program's `read` input share stdin); paths are relative to here
cd "$here" || exit 1
debug_case() {  # name program
    got="$("$bin" --debug "$2" < "debug/$1.cmd" 2>&1)"
    if [ "$got" = "$(cat "expected/debug_$1.txt")" ]; then echo "  ok    debugger: $1"; else echo "  FAIL  debugger: $1"; diff <(echo "$got") "expected/debug_$1.txt" | head -10; fail=1; fi
}
debug_case countdown samples/Countdown.txt
debug_case have_a_nice_day samples/have_a_nice_day.txt
debug_case divide debug/divide.txt
# --generate: the x86-64 code, built with simple_rt.c, must behave exactly like the interpreter
cc="${CC:-gcc}"
gen_check() {  # name sample input
    "$bin" --generate "samples/$2.txt" -o "$t/$1.s" && "$cc" -Wall "$t/$1.s" simple_rt.c -o "$t/$1" -lm || { echo "  FAIL  generated code: $1 (build)"; fail=1; return; }
    got="$("$t/$1" < "inputs/$3.in" 2>&1)"
    if [ "$got" = "$(cat "expected/$1.txt")" ]; then echo "  ok    generated code: $1"; else echo "  FAIL  generated code: $1"; fail=1; fi
}
for n in Countdown features have_a_nice_day hello_world miles_Kilometers secret_number silly_sentences; do gen_check $n $n $n; done
# runtime errors: same message, same exit code as the interpreter
gen_error() {  # program text
    printf '%s' "$1" > "$t/e.txt"
    want="$("$bin" "$t/e.txt" 2>&1 < /dev/null)"; want_rc=$?
    "$bin" --generate "$t/e.txt" -o "$t/e.s" && "$cc" "$t/e.s" simple_rt.c -o "$t/e" -lm || { echo "  FAIL  generated code error: $1 (build)"; fail=1; return; }
    got="$("$t/e" 2>&1 < /dev/null)"; rc=$?
    if [ "$got" = "$want" ] && [ $rc -eq $want_rc ] && [ $rc -eq 1 ]; then echo "  ok    generated code error: ${got##*$'\n'}"; else echo "  FAIL  generated code error: $1 ($rc: $got / $want_rc: $want)"; fail=1; fi
}
gen_error 'display x'
gen_error 'display 1 / 0'
gen_error "if 1 then display 2 end"
gen_error "display 'a' * 2"
gen_error "display -'abc'"
gen_error 'display 1 read x'
gen_error 'assign a = 5
display a + b'
# Windows target: only assembled and linked (needs a MinGW cross compiler; it cannot be run here)
if command -v x86_64-w64-mingw32-gcc >/dev/null 2>&1; then
    "$bin" --generate --target=windows samples/features.txt -o "$t/w.s" && x86_64-w64-mingw32-gcc "$t/w.s" simple_rt.c -o "$t/w.exe" 2>"$t/w.log" \
        && echo "  ok    generated code: windows target assembles and links" || { cat "$t/w.log"; echo "  FAIL  windows target"; fail=1; }
else
    echo "  skip  windows target (no x86_64-w64-mingw32-gcc)"
fi
[ $fail -eq 0 ] && echo "PASS simple interpreter" || { echo "FAIL simple interpreter"; exit 1; }
