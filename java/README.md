# Kessels GOLD engine – Java port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Requires JDK 17+ (records, switch expressions). No dependencies.

## Build and run the sample

```sh
mkdir -p /tmp/gold-java
javac -d /tmp/gold-java $(find src -name '*.java')
java -cp /tmp/gold-java com.kessels.gold.sample.Main
```
Output must equal `../docs/expected_output.txt`. (With Maven: `mvn compile exec:java`.)

## Usage

```java
Parser parser = new Parser(grammar);                       // grammar: Grammar tables
ParseResult r = parser.parseString("1 + 2");                // from a string
ParseResult f = parser.parseFile(Path.of("in.txt"),         // from a file (BOM sniffing, default UTF-8)
        ParserOptions.defaults().withTrimReductions(true).withTrace(new ConsoleTrace()));
if (r.isAccepted() && r.token() != null) System.out.println(r.token().dataText());
```

## C → Java mapping

| C | Java (`com.kessels.gold.engine`) |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | enums `SymbolKind`, `ActionKind`, `ParseStatus` (same numeric `value()`) |
| `SymbolStruct`…`GrammarStruct`, global `Grammar` | records `Symbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `Grammar` (passed in, no global) |
| `FindChar()` | `CharSet.contains` (linear < 11 units, else `Arrays.binarySearch`) |
| `InputBuf/InputSize` | `Utf16Text` (`fromString`, `fromFile`) |
| `TokenStruct` | `Token` |
| `RetrieveToken`, `ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine` (iterative) |
| `Parse`, `ParseCleanup` | `Parser`, `ParseResult` |
| `Debug` + `fprintf` | `ParseTrace` (functional interface), `ConsoleTrace`, `ParserOptions` |
| `DeleteTokens` | not needed (GC) |

## Zero-copy

`Utf16Text` wraps a read-only `CharBuffer` (a `String` is wrapped, a file is decoded straight into a `CharBuffer`).
`Token.data()` is a `CharBuffer.subSequence` view of that buffer – no characters are copied; call `dataText()` to get a `String`.

## Deviations from the C code (see docs/DESIGN.md)

* `ParseResult.lalrState()` carries the LALR state of a syntax error (C overwrites `Token->Symbol`).
* No NUL-terminator check; zero-length input returns `ACCEPT` with a null token.
* Comment-start tokens live on their own stack instead of the parse stack.
* Corrupt tables (missing goto, stack underflow) give `SYNTAX_ERROR`; `MEMORY_ERROR` is never produced.

## Added for GOLD templates
* `CharSet.ofUnits(int...)`, and `SymbolKind.of(int)`, `ActionKind.of(int)`, `ParseStatus.of(int)` – conversions from the numeric values written by the grammar template.

## Diagnostics
Compiler-style error messages (expected tokens, source line, caret): `Diagnostics.formatError(grammar, result, text, sourceName)` and `expectedSymbols(grammar, lalrState)` (`Diagnostics.java`). Format and rules: `docs/DIAGNOSTICS.md`.

## Performance
The parser compiles the grammar into flat lookup tables once (`FlatTables`); share one per grammar when using the tokenizer or LALR machine directly. See `docs/PERFORMANCE.md` and run `java/bench/run.sh`.

## Lexer and streaming
Tokens carry `end_line`/`end_column` and absolute UTF-16 `offset`/`end_offset`. `Lexer` yields the significant terminals
(comments and white space skipped) without building a tree, and a streaming lexer accepts the input in chunks with a token
stream identical to whole-text lexing. The parser reads its tokens through the same class. Details, per-language names
and limits (no push parser; token views valid until the next `feed`): [`../docs/LEXER.md`](../docs/LEXER.md).

```java
for (Token token : new Lexer(grammar, Utf16Text.fromString("1 + 2"))) {
    System.out.println(token.dataText() + " " + token.offset() + ".." + token.endOffset());
}
Lexer lexer = Lexer.streaming(grammar);
for (String chunk : chunks) { lexer.feed(chunk); for (Token token : lexer) { /* ... */ } }
lexer.finish();
for (Token token : lexer) { /* ... */ }    // lexer.status() tells why it stopped (LexStatus)
```

## Exact expected lists
`format_error` lists exactly the terminals that can follow: `Diagnostics.exactExpectedSymbols(grammar, result.lalrStack())` dry-runs every terminal on the parse stack as it was before the failing token caused any reduction (`LalrMachine` journals popped states for this). See `docs/DIAGNOSTICS.md`.

## Error recovery

Report several errors per input by skipping to a synchronizing token: `ParserOptions.defaults().withSyncTokens(";", "}")` then `result.errors()`, `result.tree()`, `Diagnostics.formatErrors(...)`. Off unless sync tokens are given. See `../docs/RECOVERY.md`.
