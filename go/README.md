# Kessels GOLD engine – Go port

Port of `engine.c`/`engine.h` (Jeroen C. Kessels, v1.8, 2006). Module `github.com/kessels/goldengine`, standard library only.

## Build / run
```
go run ./cmd/sample                    # prints docs/expected_output.txt
go run ./cmd/sample | diff - ../docs/expected_output.txt
go vet ./...
```

## Mapping C -> Go
| C | Go |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | `SymbolKind`, `ActionKind`, `ParseStatus` (`enums.go`) |
| `Grammar` global + `*Struct` | `Grammar`, `Symbol`, `DfaState`, `DfaEdge`, `Rule`, `LalrState`, `LalrAction` (`grammar.go`), passed to `NewParser` |
| `FindChar` | `charSetContains` (`charset.go`) |
| `InputBuf/InputSize` | `Utf16Text` (`NewUtf16TextFromString/FromFile/FromBytes/FromUnits`) |
| `RetrieveToken`/`ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine.Feed` (iterative) |
| `Parse`/`ParseCleanup` | `Parser.Parse/ParseString/ParseFile` -> `ParseResult` |
| `TokenStruct` | `Token` |
| `Debug` + `fprintf` | `ParseTrace` interface, `ConsoleTrace`, `ParserOptions.Trace` |
| `DeleteTokens` | garbage collector |

## Zero-copy
`Token.Data` is a `[]uint16` sub-slice of the input (full slice expression, capacity capped); `DataText()` materialises a string via `unicode/utf16`.

## Deviations from the C engine
See `docs/DESIGN.md` section 3-5: no NUL-terminator check, separate comment stack, `ParseResult.LalrState` instead of overwriting `Token.Symbol`, corrupt tables yield `SyntaxError`, `MemoryError` is never produced.

## Added for GOLD templates
* `NewCharSet(units ...uint16) []uint16` – sorted, de-duplicated character set from code units in any order (`DfaEdge.CharacterSet` must be sorted).

## Diagnostics
Compiler-style error messages (expected tokens, source line, caret): `goldengine.FormatError(grammar, result, text, sourceName)` and `ExpectedSymbols(grammar, lalrState)` (`diagnostics.go`). Format and rules: `docs/DIAGNOSTICS.md`.

## Performance
The parser compiles the grammar into flat lookup tables once (`FlatTables`); share one per grammar when using the tokenizer or LALR machine directly. See `docs/PERFORMANCE.md` and run `go/bench/run.sh`.

## Lexer and streaming
Tokens carry `end_line`/`end_column` and absolute UTF-16 `offset`/`end_offset`. `Lexer` yields the significant terminals
(comments and white space skipped) without building a tree, and a streaming lexer accepts the input in chunks with a token
stream identical to whole-text lexing. The parser reads its tokens through the same class. Details, per-language names
and limits (no push parser; token views valid until the next `feed`): [`../docs/LEXER.md`](../docs/LEXER.md).

```go
tables := gold.NewFlatTables(grammar)
lexer := gold.NewLexer(tables, gold.NewUtf16TextFromString("1 + 2"), nil)
lexer.Each(func(t *gold.Token) bool { fmt.Println(t.DataText(), t.Offset, t.EndOffset); return true })

stream := gold.NewStreamLexer(tables, nil)
for _, chunk := range chunks {
    _ = stream.Feed(chunk)
    stream.Each(func(t *gold.Token) bool { /* ... */ return true })
}
stream.Finish()
stream.Each(func(t *gold.Token) bool { /* ... */ return true })   // stream.Status() tells why it stopped
```

## Exact expected lists
`format_error` lists exactly the terminals that can follow: `ExactExpectedSymbols(g, result.LalrStack)` dry-runs every terminal on the parse stack as it was before the failing token caused any reduction (`LalrMachine` journals popped states for this). See `docs/DIAGNOSTICS.md`.

## Error recovery

Report several errors per input by skipping to a synchronizing token: `ParserOptions{SyncTokens: []string{";", "}"}}` then `result.Errors`, `result.Tree`, `FormatErrors(...)` (`CheckSyncTokens` validates names without panicking). Off unless sync tokens are given. See `../docs/RECOVERY.md`.
