# Kessels GOLD engine – C++20 port

Port of `engine.c`/`engine.h` (Jeroen C. Kessels, v1.8, 2006). Namespace `kessels::gold`, UTF-16 via `std::u16string`, zero-copy tokens via `std::u16string_view`.

## Build / run
```
g++ -std=c++20 -O2 -Wall -Wextra -Icpp/include cpp/src/*.cpp cpp/sample/main.cpp -o sample && ./sample
# or: cmake -S cpp -B build && cmake --build build
./sample | diff - docs/expected_output.txt
```
(run from the repository root)

## Mapping C -> C++
| C | C++ |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | `enum class SymbolKind/ActionKind/ParseStatus` (`types.hpp`) |
| `Grammar` global + `*Struct` | `Grammar`, `Symbol`, `DfaState`, `DfaEdge`, `Rule`, `LalrState`, `LalrAction` (`grammar.hpp`), passed to `Parser` |
| `FindChar` | `CharSet` |
| `InputBuf/InputSize` | `Utf16Text` (`from_string`, `from_utf8`, `from_file`, `from_bytes`) held by `shared_ptr<const Utf16Text>` |
| `RetrieveToken`/`ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine::feed` (iterative) |
| `Parse`/`ParseCleanup` | `Parser::parse` -> `ParseResult` |
| `TokenStruct` | `Token` (owns children) |
| `Debug` + `fprintf` | `ParseTrace`, `ConsoleTrace`, `ParserOptions::trace` |
| `DeleteTokens` | RAII |

## Zero-copy
`Token::data` is a `std::u16string_view` into the text. `ParseResult` keeps the `shared_ptr` to the text, so views stay valid as long as the result lives.

## Deviations from the C engine
See `docs/DESIGN.md` section 3-5: no NUL-terminator check, separate comment stack, `ParseResult::lalr_state` instead of overwriting `Token.Symbol`, corrupt tables yield `SyntaxError`, `std::bad_alloc` maps to `MemoryError`.

## Calc: a real parser for a GOLD grammar (`sample/calc.cpp`)

A complete calculator built on the engine for the *Basic Calculator* grammar (integers, `+ - * /`, parentheses, unary minus, whitespace):

```
"Start Symbol" = <Add Exp>
Number = {Digit}+            Whitespace = {Whitespace}+
<Add Exp>    ::= <Add Exp> '+' <Mult Exp> | <Add Exp> '-' <Mult Exp> | <Mult Exp>
<Mult Exp>   ::= <Mult Exp> '*' <Negate Exp> | <Mult Exp> '/' <Negate Exp> | <Negate Exp>
<Negate Exp> ::= '-' <Value> | <Value>
<Value>      ::= Number | '(' <Add Exp> ')'
```

| File | Role |
|---|---|
| `sample/tools/gen_calc_tables.py` | Builds the lexer DFA and the **LALR(1) tables** (canonical LR(1) merged by core, conflicts abort) and writes them in the engine's table shape — what GOLD Parser Builder would produce. |
| `sample/calc_grammar.hpp` | Generated tables + `symbol::` / `rule::` index constants (19 LALR states, no conflicts). Regenerate with `python3 sample/tools/gen_calc_tables.py`. |
| `sample/calc.cpp` | `Evaluator` (walks the tree by `reduction_rule`, so trim on/off give the same answer), checked 64-bit arithmetic, diagnostics with line:column and *expected-token* lists derived from the failing LALR state, CLI and self-test. |

```bash
g++ -std=c++20 -O2 -Iinclude src/*.cpp sample/calc.cpp -o calc     # or: cmake --build . --target gold_calc
./calc "100 - 3 * (2 + 4) / 2"          # 91
./calc --file expr.txt                   # whole file = one expression (zero-copy parse_file)
echo "(1+2)*3" | ./calc                  # stdin: one expression per line
./calc --tree "1+2*3"  |  ./calc --trace "1+2"  |  ./calc --no-trim "1+2"
./calc --selftest                        # 75 checks, both trim modes + stress cases
```
Semantics: integer division truncates toward zero; overflow, division by zero and literals above 2^63-1 are reported errors; nesting deeper than 1000 parentheses is rejected cleanly; long chains (`1+1+…`, 300 000 terms) are folded iteratively. Note: the grammar has no `--x` (unary minus applies to a `<Value>` only), so `--3` is a syntax error, as in the original grammar.

Grammar note: the original rule `<Value> ::= 'Number'` (quoted) would be the literal text "Number" in GOLD; it is treated as the terminal `Number`.

Engine fix made for this sample: `Token`'s destructor now frees the tree iteratively (a 300 000-term left-recursive chain overflowed the stack with the default recursive destructor).

## Added for GOLD templates
* `CharSet::from_units(std::initializer_list<char16_t>)` – builds a set from code units written by the grammar template.

## Diagnostics
Compiler-style error messages (expected tokens, source line, caret): `kessels::gold::format_error(grammar, result, text, source_name)` and `expected_symbols(grammar, lalr_state)` (`include/kessels/gold/diagnostics.hpp`, `src/diagnostics.cpp`). Format and rules: `docs/DIAGNOSTICS.md`.

## Performance
The parser compiles the grammar into flat lookup tables once (`FlatTables`); share one per grammar when using the tokenizer or LALR machine directly. See `docs/PERFORMANCE.md` and run `cpp/bench/run.sh`.

## Lexer and streaming
Tokens carry `end_line`/`end_column` and absolute UTF-16 `offset`/`end_offset`. `Lexer` yields the significant terminals
(comments and white space skipped) without building a tree, and a streaming lexer accepts the input in chunks with a token
stream identical to whole-text lexing. The parser reads its tokens through the same class. Details, per-language names
and limits (no push parser; token views valid until the next `feed`): [`../docs/LEXER.md`](../docs/LEXER.md).

```cpp
Lexer lexer(grammar, Utf16Text::from_string(u"1 + 2"));
for (const ScannedToken& t : lexer) { /* t.data, t.offset, t.end_offset, t.end_line, t.end_column */ }

Lexer stream = Lexer::streaming(grammar);
for (auto chunk : chunks) { stream.feed(chunk); for (const auto& t : stream) { /* ... */ } }
stream.finish();
for (const auto& t : stream) { /* ... */ }      // lex_status_name(stream.status()) tells why it stopped
```

## Exact expected lists
`format_error` lists exactly the terminals that can follow: `exact_expected_symbols(grammar, result.lalr_stack)` dry-runs every terminal on the parse stack as it was before the failing token caused any reduction (`LalrMachine` journals popped states for this). See `docs/DIAGNOSTICS.md`.

## Error recovery

Report several errors per input by skipping to a synchronizing token: `options.sync_tokens = {u";", u"}"};` then `result.errors`, `result.tree`, `format_errors(...)`. Off unless sync tokens are given. See `../docs/RECOVERY.md`.

## Simple interpreter

`sample/simple/` is a complete interpreter for the Simple grammar built on the typed AST (`RealSimpleVisitor`), with a MinGW `makefile.win`. See `sample/simple/README.md`.
