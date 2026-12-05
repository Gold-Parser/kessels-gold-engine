# Kessels GOLD engine – Swift port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Swift 5.9+, no dependencies besides the standard library (Glibc/Darwin for file I/O). Tested with Swift 6.0.3 (Linux, language mode 5).

## Build and run the sample

```sh
swiftc -O -parse-as-library -module-name GoldEngine -emit-module -emit-module-path GoldEngine.swiftmodule \
  -emit-library -static -wmo Sources/GoldEngine/*.swift -o libGoldEngine.a
swiftc -O -I . -L . -lGoldEngine sample/*.swift -o sample_swift && ./sample_swift
```
Output must equal `../docs/expected_output.txt`. There is no `Package.swift`: the engine is built straight with `swiftc`,
as `templates/run_test.sh` and `bench/run.sh` do (a program with top-level code needs its file to be called `main.swift`).

## Usage

```swift
import GoldEngine

let parser = Parser(grammar)                                    // grammar: Grammar tables
let r = try parser.parseString("1 + 2")                         // from a string
let f = try parser.parseFile("in.txt",                          // from a file (BOM sniffing, default UTF-8)
    options: ParserOptions(trimReductions: true, trace: ConsoleTrace()))
if r.isAccepted, let token = r.token { print(Tree.text(token)) }
```

## Mapping (module `GoldEngine`)

| C | Swift |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | enums `SymbolKind`, `ActionKind`, `ParseStatus` (raw values are the C numbers) |
| `SymbolStruct`…`GrammarStruct` | `Symbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `Grammar`, `CharSet` (passed in, no global) |
| `FindChar()` | `CharSet.contains` (linear < 11 units, else binary search) |
| `InputBuf/InputSize` | `Utf16Text` (`fromString`, `fromFile`) |
| `TokenStruct` | `Token` (final class) |
| `RetrieveToken`, `ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine` (iterative) |
| `Parse`, `ParseCleanup` | `Parser`, `ParseResult` |
| `Debug` + `fprintf` | `ParseTrace`, `ConsoleTrace`, `ParserOptions` |
| `DeleteTokens` | not needed (ARC; `Token.deinit` frees deep trees iteratively) |

## Notes
* Offsets, lines and columns are UTF-16 code units like every other port. `Token.data` is an `ArraySlice<UInt16>` that shares the
  input buffer (zero copy); `Token.dataText` makes a `String` (a lone surrogate becomes U+FFFD). It is nil for reductions and EOF.
* `Diagnostics` and `Tree` are caseless enums with static functions (`Diagnostics.diagnose`, `Tree.walk`, ...).
* Parsing throws: `ParserArgumentError` for an unknown synchronizing token, `FileReadError` when a file cannot be read.
* The typed-AST visitor needs a `defaultResult` for `visitDefault`: `AstVisitor<Int>` subclasses call
  `super.init(defaultResult: 0)`; use `AstVisitor<Void>` with `()` for side-effect-only visitors.
* The generated grammar tables are explicitly typed Swift arrays, which keeps type checking fast even for large grammars.
* Very deep trees (hundreds of thousands of levels) are handled: parsing, the Tree utilities and the AST builder are iterative,
  and `Token.deinit` releases children with a loop instead of recursion.
* `Lexer.tokens` is a sequence (`for t in lexer.tokens`); `Lexer.streaming(tables)` + `feed` / `finish`.

Docs: `../docs/DIAGNOSTICS.md`, `HINTS.md`, `LEXER.md`, `TREE.md`, `RECOVERY.md`. Benchmark: `bench/run.sh`.
