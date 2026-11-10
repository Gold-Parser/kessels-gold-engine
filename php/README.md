# Kessels GOLD engine – PHP port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Design contract: `../docs/DESIGN.md`.

## Run
Requires PHP 8.2+ with `mbstring` (tested on 8.3). No composer install needed; the sample has its own PSR-4 autoloader.

```
php sample/sample.php          # prints the output of docs/expected_output.txt
```
As a library: `composer.json` declares PSR-4 `Kessels\GoldEngine\` → `src/`.

## Usage
```php
$parser = new Parser(SumGrammar::create(), trimReductions: true);
$result = $parser->parseString('1 + 2');      // or parseFile($path), or parse(Utf16Text)
if ($result->isAccepted()) { echo $result->token->dataText(); }
```

## C → PHP mapping
| C | PHP |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | backed enums `SymbolKind`, `ActionKind`, `ParseStatus` (same values) |
| `*Struct` tables, global `Grammar` | readonly `Symbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `Grammar` |
| `FindChar` | `CharSet::contains` (linear < 11 entries, else binary search) |
| `InputBuf/InputSize` | `Utf16Text` (`fromString`, `fromFile`, `fromBytes`) |
| `RetrieveToken/ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine::feed` (iterative) |
| `Parse/ParseCleanup` | `Parser::parse` → `ParseResult` |
| `Debug` + `fprintf` | `ParseTrace` interface, `ConsoleTrace` |

## Zero-copy
`Utf16Text` stores UTF-16LE bytes in one binary string and reads units with `ord()` arithmetic. `slice()` returns a `Utf16Slice` view (text, offset, length); `Token::$data` is such a view and `toString()` converts to UTF-8 on demand. Keep the `Utf16Text` alive (the view holds a reference to it).

## Deviations from the C code
- `DeleteTokens` is unnecessary (garbage collection); `MemoryError` is never produced.
- `ParseResult::$lalrState` carries the LALR state on syntax errors (C overwrote `Token->Symbol`).
- Corrupt tables yield `SyntaxError`; no NUL-terminator check. Charsets built from strings cover the BMP only.

## Diagnostics
Compiler-style error messages (expected tokens, source line, caret): `Diagnostics::formatError($grammar, $result, $text, $sourceName)` and `::expectedSymbols()` (`src/Diagnostics.php`). Format and rules: `docs/DIAGNOSTICS.md`.

## Performance
The parser compiles the grammar into flat lookup tables once (`FlatTables`); share one per grammar when using the tokenizer or LALR machine directly. See `docs/PERFORMANCE.md` and run `php/bench/run.sh`.

## Lexer and streaming
Tokens carry `end_line`/`end_column` and absolute UTF-16 `offset`/`end_offset`. `Lexer` yields the significant terminals
(comments and white space skipped) without building a tree, and a streaming lexer accepts the input in chunks with a token
stream identical to whole-text lexing. The parser reads its tokens through the same class. Details, per-language names
and limits (no push parser; token views valid until the next `feed`): [`../docs/LEXER.md`](../docs/LEXER.md).

```php
foreach (new Lexer($grammar, Utf16Text::fromString('1 + 2')) as $token) {
    echo $token->dataText(), ' ', $token->offset, '..', $token->endOffset, "\n";
}
$lexer = Lexer::streaming($grammar);
foreach ($chunks as $chunk) { $lexer->feed($chunk); foreach ($lexer as $token) { /* ... */ } }
$lexer->finish();
foreach ($lexer as $token) { /* ... */ }   // $lexer->status tells why it stopped (LexStatus)
```

## Exact expected lists
`format_error` lists exactly the terminals that can follow: `Diagnostics::exactExpectedSymbols($grammar, $result->lalrStack)` dry-runs every terminal on the parse stack as it was before the failing token caused any reduction (`LalrMachine` journals popped states for this). See `docs/DIAGNOSTICS.md`.

## Error recovery

Report several errors per input by skipping to a synchronizing token: `new Parser($grammar, syncTokens: [';', '}'])` then `$result->errors`, `$result->tree`, `Diagnostics::formatErrors(...)`. Off unless sync tokens are given. See `../docs/RECOVERY.md`.
