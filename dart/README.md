# Kessels GOLD engine – Dart port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Dart 3, no dependencies (`dart:core`, `dart:io`, `dart:convert`, `dart:typed_data`). Tested with Dart 3.14.2.

## Build and run the sample

```sh
dart compile exe sample/sample.dart -o sample_dart && ./sample_dart    # or: dart run sample/sample.dart
```
Output must equal `../docs/expected_output.txt`. The sample imports the library by relative path, so no `pub get` is needed.

## Usage

```dart
import 'package:kessels_gold_engine/kessels_gold_engine.dart';

final parser = Parser(grammar);                              // grammar: Grammar tables
final r = parser.parseString('1 + 2');                       // from a string
final f = parser.parseFile('in.txt',                         // from a file (BOM sniffing, default UTF-8)
    ParserOptions(trimReductions: true, trace: ConsoleTrace()));
if (r.isAccepted && r.token != null) print(Tree.text(r.token!));
```

## Mapping (library `kessels_gold_engine`)

| C | Dart |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | enums `SymbolKind`, `ActionKind` (`goto_`), `ParseStatus` (`SymbolKind.fromValue(n)` for the C numbers) |
| `SymbolStruct`…`GrammarStruct` | classes `Symbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `Grammar`, `CharSet` (passed in, no global) |
| `FindChar()` | `CharSet.contains` (linear < 11 units, else binary search) |
| `InputBuf/InputSize` | `Utf16Text` (`fromString`, `fromFile`) |
| `TokenStruct` | `Token` |
| `RetrieveToken`, `ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine` (iterative) |
| `Parse`, `ParseCleanup` | `Parser`, `ParseResult` |
| `Debug` + `fprintf` | `ParseTrace`, `ConsoleTrace`, `ParserOptions` |
| `DeleteTokens` | not needed (GC) |

## Notes
* A Dart `String` is UTF-16, so offsets and columns match every other port. Dart has no string views: `Token.data` and
  `Utf16Text.slice` are `substring` copies (not zero-copy, like Java/JavaScript). `Token.data` is null for reductions and EOF.
* `Diagnostics`, `Tree` are static classes (`Diagnostics.diagnose`, `Tree.walk`, ...). `Tree.text` is the concatenated text.
* An unknown synchronizing token throws `ArgumentError`.
* The typed-AST visitor returns `null as R` from `visitDefault`, so use a nullable `R` (`AstVisitor<Object?>`) when you rely on
  the default; a visitor that overrides every rule method can use `int`.
* `Lexer.tokens` is a `sync*` iterable (`for (final t in lexer.tokens)`); `Lexer.streaming(tables)` + `feed` / `finish`.
* Dart's `print`/`stdout` write UTF-8; the generated interpreters are compiled with `dart compile exe` (`templates/run_test.sh`
  builds a `package_config.json` by hand, so no network or `pub get` is needed).

Docs: `../docs/DIAGNOSTICS.md`, `HINTS.md`, `LEXER.md`, `TREE.md`, `RECOVERY.md`. Benchmark: `bench/run.sh`.
