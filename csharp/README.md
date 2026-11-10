# Kessels GOLD engine – C# port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Targets .NET 8 (C# 12), no NuGet dependencies.

## Build and run the sample

```sh
dotnet build GoldEngine.sln
dotnet run --project Sample
```
Output must equal `../docs/expected_output.txt`.
(If NuGet is unreachable, `dotnet restore GoldEngine.sln --source <empty dir>` works: there are no packages to fetch.)

## Usage

```csharp
using Kessels.Gold.Engine;

var parser = new Parser(grammar);                        // grammar: Grammar tables
ParseResult r = parser.ParseString("1 + 2");              // from a string
ParseResult f = parser.ParseFile("in.txt",                // from a file (BOM sniffing, default UTF-8)
    new ParserOptions(TrimReductions: true, Trace: new ConsoleTrace()));
if (r.IsAccepted && r.Token is { } root) Console.WriteLine(root.DataText());
```

## C → C# mapping (namespace `Kessels.Gold.Engine`)

| C | C# |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | enums `SymbolKind`, `ActionKind`, `ParseStatus` (same numeric values) |
| `SymbolStruct`…`GrammarStruct`, global `Grammar` | records `Symbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `Grammar` (passed in, no global) |
| `FindChar()` | `CharSet.Contains` (linear < 11 units, else `Array.BinarySearch`) |
| `InputBuf/InputSize` | `Utf16Text` (`FromString`, `FromFile`) |
| `TokenStruct` | `Token` |
| `RetrieveToken`, `ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine` (iterative) |
| `Parse`, `ParseCleanup` | `Parser`, `ParseResult` |
| `Debug` + `fprintf` | `IParseTrace`, `ConsoleTrace`, `ParserOptions` |
| `DeleteTokens` | not needed (GC) |

## Zero-copy

`Utf16Text` holds a `ReadOnlyMemory<char>` (a `string` is wrapped without copying; a file is decoded once).
`Token.Data` is a `ReadOnlyMemory<char>?` slice of it; `DataText()` materialises a `string`.
The tokenizer reads through `ReadOnlySpan<char>`.

## Deviations from the C code (see docs/DESIGN.md)

* `ParseResult.LalrState` carries the LALR state of a syntax error (C overwrites `Token->Symbol`).
* No NUL-terminator check; zero-length input returns `Accept` with a null token.
* Comment-start tokens live on their own stack instead of the parse stack.
* Corrupt tables (missing goto, stack underflow) give `SyntaxError`; `MemoryError` is never produced.

## Added for GOLD templates
* `CharSet.FromUnits(params int[])` – builds a set from the UTF-16 code unit numbers written by the GOLD grammar template (any order).

## Diagnostics
Compiler-style error messages (expected tokens, source line, caret): `Diagnostics.FormatError(grammar, result, text, sourceName)` and `ExpectedSymbols(grammar, lalrState)` (`GoldEngine/Diagnostics.cs`). Format and rules: `docs/DIAGNOSTICS.md`.

## Performance
The parser compiles the grammar into flat lookup tables once (`FlatTables`); share one per grammar when using the tokenizer or LALR machine directly. See `docs/PERFORMANCE.md` and run `csharp/bench/run.sh`.

## Lexer and streaming
Tokens carry `end_line`/`end_column` and absolute UTF-16 `offset`/`end_offset`. `Lexer` yields the significant terminals
(comments and white space skipped) without building a tree, and a streaming lexer accepts the input in chunks with a token
stream identical to whole-text lexing. The parser reads its tokens through the same class. Details, per-language names
and limits (no push parser; token views valid until the next `feed`): [`../docs/LEXER.md`](../docs/LEXER.md).

```csharp
foreach (var token in new Lexer(grammar, Utf16Text.FromString("1 + 2")))
    Console.WriteLine($"{token.DataText()} {token.Offset}..{token.EndOffset}");

var lexer = Lexer.Streaming(grammar);
foreach (var chunk in chunks) { lexer.Feed(chunk); foreach (var token in lexer) { /* ... */ } }
lexer.Finish();
foreach (var token in lexer) { /* ... */ }  // lexer.Status tells why it stopped (LexStatus)
```

## Exact expected lists
`format_error` lists exactly the terminals that can follow: `Diagnostics.ExactExpectedSymbols(grammar, result.LalrStack)` dry-runs every terminal on the parse stack as it was before the failing token caused any reduction (`LalrMachine` journals popped states for this). See `docs/DIAGNOSTICS.md`.

## Error recovery

Report several errors per input by skipping to a synchronizing token: `new ParserOptions(SyncTokens: [";", "}"])` then `result.Errors`, `result.Tree`, `Diagnostics.FormatErrors(...)`. Off unless sync tokens are given. See `../docs/RECOVERY.md`.
