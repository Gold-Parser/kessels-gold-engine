# Kessels GOLD engine – D port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Plain D (Phobos only), tested with LDC 1.36 (D 2.106). `dub.sdl` is provided but was not run.

## Build and run the sample

```sh
ldc2 -O -Isource -Isample source/gold/engine/*.d sample/*.d -of=sample_d
./sample_d
```
Output must equal `../docs/expected_output.txt`.

## Usage

```d
import gold.engine;

auto parser = new Parser(grammar);                        // grammar: Grammar tables
ParseResult r = parser.parseString("1 + 2");               // from a string
ParseResult f = parser.parseFile("in.txt",                 // from a file (BOM sniffing, default UTF-8)
    ParserOptions(true, new ConsoleTrace()));
if (r.isAccepted && r.token !is null) writeln(r.token.dataText);
```

## Mapping (package `gold.engine`, `import gold.engine;` re-exports every module)

| C | D |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | enums `SymbolKind`, `ActionKind` (`goto_`, `goto` is a keyword), `ParseStatus` (same numeric values) |
| `SymbolStruct`…`GrammarStruct` | structs `Symbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `CharSet`; class `Grammar` (passed in, no global) |
| `FindChar()` | `CharSet.contains` (linear < 11 units, else binary search) |
| `InputBuf/InputSize` | `Utf16Text` (`fromString`, `fromUnits`, `fromFile`) over a `wstring` |
| `TokenStruct` | `Token` (class) |
| `RetrieveToken`, `ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine` (iterative) |
| `Parse`, `ParseCleanup` | `Parser`, `ParseResult` (struct) |
| `Debug` + `fprintf` | `IParseTrace`, `ConsoleTrace`, `ParserOptions` (struct) |
| `DeleteTokens` | not needed (GC) |

## UTF-16 and zero-copy

D strings are UTF-8, so the engine works on `wstring` (UTF-16) to keep offsets, columns and lone-surrogate behaviour
identical to the other ports. `Token.data` is a `wstring` slice of the input (zero-copy); `Token.hasData` tells a
token without text (EOF, reductions) from one with text; `Token.dataText` converts to a UTF-8 `string` (a lone
surrogate becomes U+FFFD, because a D `string` cannot hold one). `Utf16Text.fromFile` decodes invalid UTF-8 to U+FFFD.
Optional values (`Diagnostic.label`, `range`, `found`) are `std.typecons.Nullable`.

## Deviations from the C code (see docs/DESIGN.md)

* `ParseResult.lalrState` carries the LALR state of a syntax error (C overwrites `Token->Symbol`).
* No NUL-terminator check; zero-length input returns `accept` with a null token.
* Comment-start tokens live on their own stack instead of the parse stack.
* Corrupt tables give `syntaxError`; `memoryError` is never produced.
* `Tree.text` is called `textOf` (`text` clashes with `std.conv.text`).

## Added for GOLD templates
`CharSet.fromUnits(int[]...)`. Templates are in `templates/` (grammar, interpreter, typed AST); `templates/run_test.sh`
expands them with `tools/pgt/pgt_expand.py`, builds with `ldc2` and checks all oracles. D has no virtual template
methods, so the typed-AST visitor dispatches with a generated `switch` (see `docs/TREE.md`).

## Diagnostics, hints, lexer, tree, recovery
`diagnose`, `renderText`, `renderJson`, `renderLsp`, `formatError(s)`, `didYouMean`, `editDistance`, `lexesAs`
(`docs/DIAGNOSTICS.md`, `docs/HINTS.md`); `Lexer` with `foreach` and `Lexer.streaming` (`docs/LEXER.md`); `walk`
(a lazy range), `visit`, `toSexp` … (`docs/TREE.md`); error recovery with `ParserOptions(false, null, [";", "}"], n)`
(`docs/RECOVERY.md`). Benchmark: `d/bench/run.sh`.
