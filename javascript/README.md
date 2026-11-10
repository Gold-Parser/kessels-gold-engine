# Kessels GOLD engine – JavaScript port

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
Design contract: `../docs/DESIGN.md`.

## Run
Requires Node 18+ (tested on 22). No dependencies, no build step.

```
node sample/sample.js          # prints the output of docs/expected_output.txt
```

## Usage
```js
import { Parser, Utf16Text, ConsoleTrace } from './src/index.js';
import { createSumGrammar } from './sample/sumGrammar.js';

const parser = new Parser(createSumGrammar(), { trimReductions: true });
const result = parser.parseString('1 + 2');          // or parseFile(path), or parse(Utf16Text)
if (result.isAccepted) console.log(result.token.children.length);
```

## C → JavaScript mapping
| C | JavaScript |
|---|---|
| `SYMBOL*`, `ACTION*`, `PARSE*` | frozen enums `SymbolKind`, `ActionKind`, `ParseStatus` (same values) |
| `*Struct` tables, global `Grammar` | immutable `GrammarSymbol`, `DfaEdge`, `DfaState`, `Rule`, `LalrAction`, `LalrState`, `Grammar` (passed to `Parser`) |
| `FindChar` | `CharSet.contains` (linear < 11 entries, else binary search) |
| `InputBuf/InputSize` | `Utf16Text` (`fromString`, `fromFile`, `fromBytes`) |
| `RetrieveToken/ReadString` | `DfaTokenizer` |
| `ParseToken` | `LalrMachine.feed` (iterative) |
| `Parse/ParseCleanup` | `Parser.parse` → `ParseResult` |
| `Debug` + `fprintf` | optional `trace` object (`ConsoleTrace`) |

## Zero-copy
`Utf16Text` keeps one `Uint16Array`; `slice()` returns `subarray` views and `Token.data` is such a view. `Token.dataText` decodes on demand. Views stay valid while the text is referenced.

## Deviations from the C code
- `DeleteTokens` is unnecessary (garbage collection); `MemoryError` is never produced.
- `ParseResult.lalrState` carries the LALR state on syntax errors (C overwrote `Token->Symbol`).
- Corrupt tables yield `SyntaxError` instead of undefined behaviour; no NUL-terminator check.

## Diagnostics
Compiler-style error messages (expected tokens, source line, caret): `formatError(grammar, result, text, sourceName)` and `expectedSymbols(grammar, lalrState)` (`src/diagnostics.js`). Format and rules: `docs/DIAGNOSTICS.md`.

## Performance
The parser compiles the grammar into flat lookup tables once (`FlatTables`); share one per grammar when using the tokenizer or LALR machine directly. See `docs/PERFORMANCE.md` and run `javascript/bench/run.sh`.

## Lexer and streaming
Tokens carry `end_line`/`end_column` and absolute UTF-16 `offset`/`end_offset`. `Lexer` yields the significant terminals
(comments and white space skipped) without building a tree, and a streaming lexer accepts the input in chunks with a token
stream identical to whole-text lexing. The parser reads its tokens through the same class. Details, per-language names
and limits (no push parser; token views valid until the next `feed`): [`../docs/LEXER.md`](../docs/LEXER.md).

```js
import { Lexer } from './src/index.js';
for (const token of new Lexer(grammar, Utf16Text.fromString('1 + 2'))) console.log(token.offset, token.endOffset);

const lexer = Lexer.streaming(grammar);
for (const chunk of chunks) { lexer.feed(chunk); for (const token of lexer) { /* ... */ } }
lexer.finish();
for (const token of lexer) { /* ... */ }   // lexer.status tells why it stopped (LexStatus)
```

## Exact expected lists
`format_error` lists exactly the terminals that can follow: `exactExpectedSymbols(grammar, result.lalrStack)` dry-runs every terminal on the parse stack as it was before the failing token caused any reduction (`LalrMachine` journals popped states for this). See `docs/DIAGNOSTICS.md`.

## Error recovery

Report several errors per input by skipping to a synchronizing token: `new Parser(grammar, { syncTokens: [";", "}"] })` then `result.errors`, `result.tree`, `formatErrors(grammar, result, text)`. Off unless sync tokens are given. See `../docs/RECOVERY.md`.
