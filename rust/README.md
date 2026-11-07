# Kessels GOLD engine – Rust port

Port of `engine.c`/`engine.h` (Jeroen C. Kessels, v1.8, 2006). Zero dependencies, UTF-16 (`u16`) text, zero-copy tokens.

## Build / run
```
cargo run --example sample          # prints docs/expected_output.txt
cargo run -q --example sample | diff - ../docs/expected_output.txt
```

## Mapping C -> Rust
| C | Rust |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | `SymbolKind`, `ActionKind`, `ParseStatus` (`enums.rs`) |
| `Grammar` global + `*Struct` | `Grammar`, `Symbol`, `DfaState`, `DfaEdge`, `Rule`, `LalrState`, `LalrAction` (`grammar.rs`), passed to `Parser::new` |
| `FindChar` | `CharSet::contains` (`charset.rs`) |
| `InputBuf/InputSize` | `Utf16Text` (`from_str`, `from_file`, `from_bytes`, `from_units`) |
| `RetrieveToken`/`ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine::feed` (iterative) |
| `Parse`/`ParseCleanup` | `Parser::parse` -> `ParseResult` |
| `TokenStruct` | `Token<'a>` |
| `Debug` + `fprintf` | `ParseTrace` trait, `ConsoleTrace`, option `with_trace` |
| `DeleteTokens` | ownership / `Drop` |

## Zero-copy
`Token<'a>.data` is `Option<&'a [u16]>` borrowed from the `Utf16Text`; the lifetime ties tokens to the text, so views cannot dangle.
Because tokens borrow the text, convenience helpers cannot return them from a temporary: use `Parser::parse(&text, ..)` with a text you own, or the closure based `parse_string_with` / `parse_file_with`.

## Deviations from the C engine
See `docs/DESIGN.md` section 3-5: no NUL-terminator check, separate comment stack, `ParseResult.lalr_state` instead of overwriting `Token.Symbol`, corrupt tables yield `SyntaxError`, `MemoryError` is never produced.

## Added for GOLD templates
* `SymbolKind::from_code(u8)` / `ActionKind::from_code(u8)` – `const` conversions from the numeric values written by the grammar template.
* (`CharSet::from_units` already existed; it sorts and de-duplicates.)

## Diagnostics
Compiler-style error messages (expected tokens, source line, caret): `gold_engine::format_error(&grammar, &result, &text, source_name)` and `expected_symbols(&grammar, lalr_state)` (`src/diagnostics.rs`). Format and rules: `docs/DIAGNOSTICS.md`.

## Performance
The parser compiles the grammar into flat lookup tables once (`FlatTables`); share one per grammar when using the tokenizer or LALR machine directly. See `docs/PERFORMANCE.md` and run `rust/bench/run.sh`.

## Exact expected lists
`format_error` lists exactly the terminals that can follow: `exact_expected_symbols(grammar, &result.lalr_stack)` dry-runs every terminal on the parse stack as it was before the failing token caused any reduction (`LalrMachine` journals popped states for this). See `docs/DIAGNOSTICS.md`.
